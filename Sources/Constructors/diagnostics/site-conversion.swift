import Foundation
import HTML

// The conversion checks: whether a page that asks the visitor to act is
// built to persuade, once found. Separate from the search standards; from
// the conversion guide (artifacts guides/conversion, plans
// code/webs/proposals/2026-12-18-conversion-checks.md). One practitioner's
// defaults, so warnings and notices only: a page that deviates declares an
// exception with its reason.

// MARK: - Rules

public extension Site.DiagnosticRule {
    static let conversionHeadlineBrand: Self = "conversion.h1_brand"
    static let conversionHeadlineQuestion: Self = "conversion.h1_question"
    static let conversionHeadlineSpecific: Self = "conversion.h1_specific"
    static let conversionHeadlineShort: Self = "conversion.h1_short"
    static let conversionBuzzwords: Self = "conversion.buzzwords"
    static let conversionLabelHeadings: Self = "conversion.label_headings"
    static let conversionActionLabels: Self = "conversion.action_labels"
    static let conversionYouWe: Self = "conversion.you_we"
    static let conversionReadability: Self = "conversion.readability"
    static let conversionParagraphs: Self = "conversion.paragraphs"
    static let conversionFormHeading: Self = "conversion.form_heading"
    static let conversionFormReducer: Self = "conversion.form_reducer"
    static let conversionFormFields: Self = "conversion.form_fields"
    static let conversionOnPageForm: Self = "conversion.onpage_form"
    static let conversionHeroAction: Self = "conversion.hero_action"
    static let conversionHeroProof: Self = "conversion.hero_proof"
    static let conversionCloser: Self = "conversion.closer"
    static let conversionActionSpread: Self = "conversion.action_spread"
    static let conversionProofCarousel: Self = "conversion.proof_carousel"
    static let conversionProofOffsite: Self = "conversion.proof_offsite"
    static let conversionProofAttribution: Self = "conversion.proof_attribution"
    static let conversionScarcity: Self = "conversion.scarcity"
    static let conversionFAQ: Self = "conversion.faq"
    static let conversionSteps: Self = "conversion.steps"
    static let conversionNavigation: Self = "conversion.navigation"
    static let conversionMotion: Self = "conversion.motion"

    /// The conversion checks (2026-12-18), in report order.
    static let conversion: [Self] = [
        .conversionHeadlineBrand, .conversionHeadlineQuestion, .conversionHeadlineSpecific, .conversionHeadlineShort,
        .conversionBuzzwords, .conversionLabelHeadings, .conversionActionLabels, .conversionYouWe,
        .conversionReadability, .conversionParagraphs,
        .conversionHeroAction, .conversionHeroProof, .conversionCloser, .conversionActionSpread,
        .conversionOnPageForm, .conversionFormHeading, .conversionFormReducer, .conversionFormFields,
        .conversionProofCarousel, .conversionProofOffsite, .conversionProofAttribution,
        .conversionScarcity, .conversionFAQ, .conversionSteps, .conversionNavigation, .conversionMotion,
    ]

    /// Conversion checks that only advise (notices).
    static let conversionAdvisory: Set<Self> = [
        .conversionHeadlineSpecific, .conversionHeadlineShort, .conversionReadability, .conversionParagraphs,
        .conversionActionSpread, .conversionOnPageForm, .conversionProofAttribution, .conversionFAQ,
        .conversionSteps, .conversionMotion,
    ]

    /// What a conversion rule checks, in one line; nil for other rules.
    var conversionExplanation: String? {
        switch self {
        case .conversionHeadlineBrand: return "The h1 states an outcome, not the brand or a welcome"
        case .conversionHeadlineQuestion: return "The h1 is a statement, not a question"
        case .conversionHeadlineSpecific: return "The h1 or the line under it has a number or timeframe"
        case .conversionHeadlineShort: return "The h1 is a full benefit (5 words or more)"
        case .conversionBuzzwords: return "Headings carry no buzzwords (transform, unlock, oplossingen)"
        case .conversionLabelHeadings: return "Section headings state a claim, not a label (\"Wat klanten zeggen\")"
        case .conversionActionLabels: return "Buttons that convert say what the visitor gets (not \"Verzenden\")"
        case .conversionYouWe: return "Headings and the opening speak about \"je/jij\" more than \"wij/ons\""
        case .conversionReadability: return "The main text reads easily (Flesch 60+, sentences of 20 words or fewer)"
        case .conversionParagraphs: return "No paragraph runs over 80 words"
        case .conversionHeroAction: return "The opening (before the first h2) offers a way to act"
        case .conversionHeroProof: return "The opening shows two kinds of proof (rating, reviews, counts, a quote)"
        case .conversionCloser: return "The last section offers a way to act"
        case .conversionActionSpread: return "No run of three sections without a way to act"
        case .conversionOnPageForm: return "The page has its own form (a CTA to a form on the page converts best)"
        case .conversionFormHeading: return "A form's heading promises the payoff, not \"Neem contact op\""
        case .conversionFormReducer: return "Each form says what lowers the risk (gratis, vrijblijvend, binnen 24 uur)"
        case .conversionFormFields: return "Forms ask 4 fields or fewer, one full-name field, phone after email"
        case .conversionProofCarousel: return "Reviews are laid out in the open, not in a carousel or sideways rail"
        case .conversionProofOffsite: return "Proof doesn't link off the site"
        case .conversionProofAttribution: return "Quoted reviews name who said them"
        case .conversionScarcity: return "No countdowns or \"nog maar N plekken\""
        case .conversionFAQ: return "Home and service pages answer objections in an FAQ"
        case .conversionSteps: return "\"How it works\" has 3 or 4 steps"
        case .conversionNavigation: return "The menu has 7 items or fewer and no \"Home\""
        case .conversionMotion: return "No endless or scroll-bound animation (parallax, tickers)"
        default: return nil
        }
    }
}

public extension Site.Page.Kind {
    /// Pages that ask the visitor to act: the conversion checks run on them.
    var converts: Bool {
        switch self {
        case .home, .service, .contact, .area: return true
        default: return false
        }
    }
}

// MARK: - Lists

public extension Site {
    /// The conversion checks' limits and lists (`Thresholds.conversion`).
    /// Dutch and English in one list each, compared lowercased.
    struct ConversionThresholds:
        Sendable,
        Hashable
    {
        public var formFields: Int
        public var navigationItems: Int
        public var readingEase: Double
        public var sentenceWords: Double
        public var paragraphWords: Int
        public var headlineWords: Int
        /// Headings that name a section instead of saying something.
        public var labelHeadings: Set<String>
        public var buzzwords: [String]
        /// Labels that say nothing about what the visitor gets.
        public var actionLabels: Set<String>
        public var formHeadings: Set<String>
        public var welcomes: [String]
        public var questionOpeners: [String]
        public var reducers: [String]
        public var you: Set<String>
        public var we: Set<String>
        public var faqHeadings: [String]
        public var stepHeadings: [String]
        public var homeLabels: Set<String>

        public init(
            formFields: Int = 4,
            navigationItems: Int = 7,
            readingEase: Double = 60,
            sentenceWords: Double = 20,
            paragraphWords: Int = 80,
            headlineWords: Int = 5,
            labelHeadings: Set<String> = ConversionThresholds.defaultLabelHeadings,
            buzzwords: [String] = ConversionThresholds.defaultBuzzwords,
            actionLabels: Set<String> = ConversionThresholds.defaultActionLabels,
            formHeadings: Set<String> = ConversionThresholds.defaultFormHeadings,
            welcomes: [String] = ["welkom bij", "welkom op", "welcome to"],
            questionOpeners: [String] = ConversionThresholds.defaultQuestionOpeners,
            reducers: [String] = ConversionThresholds.defaultReducers,
            you: Set<String> = ["je", "jij", "jou", "jouw", "u", "uw", "you", "your", "yours"],
            we: Set<String> = ["wij", "we", "ons", "onze", "our", "us", "ours"],
            faqHeadings: [String] = ["veelgestelde vragen", "vragen", "faq", "questions"],
            stepHeadings: [String] = ["hoe werkt", "zo werkt", "in stappen", "stappenplan", "how it works", "steps"],
            homeLabels: Set<String> = ["home", "start", "homepagina", "startpagina"]
        ) {
            self.formFields = formFields
            self.navigationItems = navigationItems
            self.readingEase = readingEase
            self.sentenceWords = sentenceWords
            self.paragraphWords = paragraphWords
            self.headlineWords = headlineWords
            self.labelHeadings = labelHeadings
            self.buzzwords = buzzwords
            self.actionLabels = actionLabels
            self.formHeadings = formHeadings
            self.welcomes = welcomes
            self.questionOpeners = questionOpeners
            self.reducers = reducers
            self.you = you
            self.we = we
            self.faqHeadings = faqHeadings
            self.stepHeadings = stepHeadings
            self.homeLabels = homeLabels
        }

        public static let standard = ConversionThresholds()

        public static let defaultLabelHeadings: Set<String> = [
            "onze diensten", "diensten", "wat wij doen", "wat we doen", "hoe werkt het", "hoe het werkt",
            "ervaringen", "reviews", "beoordelingen", "recensies", "wat klanten zeggen", "wat onze klanten zeggen",
            "wat andere hondeneigenaren zeggen", "wat anderen zeggen", "waarom wij", "waarom kiezen voor ons",
            "over ons", "contact", "neem contact op", "offerte aanvragen", "voordelen", "onze voordelen",
            "our services", "services", "what we do", "how it works", "testimonials", "what our customers say",
            "what people say", "why choose us", "about us", "contact us", "get a quote", "features", "benefits",
        ]

        public static let defaultBuzzwords: [String] = [
            "transformeer", "transformatie", "ontgrendel", "revolutionair", "next level", "naar een hoger niveau",
            "oplossingen", "wereldklasse", "ultieme",
            "transform", "elevate", "unlock", "revolutionize", "world-class", "solutions", "next-level", "ultimate",
        ]

        public static let defaultActionLabels: Set<String> = [
            "verzenden", "versturen", "verstuur", "submit", "send", "klik hier", "click here",
            "meer info", "meer informatie", "lees meer", "learn more", "read more",
            "neem contact op", "contact", "contact us", "aanmelden", "get started", "start", "ok", "volgende",
        ]

        public static let defaultFormHeadings: Set<String> = [
            "contact", "neem contact op", "contactformulier", "contact opnemen", "offerte aanvragen", "aanvraag",
            "aanvraagformulier", "laten we praten", "contact us", "get in touch", "get a quote", "book a call", "let's talk",
        ]

        public static let defaultQuestionOpeners: [String] = [
            "wil je", "wilt u", "ben je", "bent u", "heb je", "heeft u", "zoek je", "zoekt u",
            "do you", "are you", "want to", "looking for",
        ]

        public static let defaultReducers: [String] = [
            "gratis", "vrijblijvend", "geen verplichting", "zonder verplichting", "garantie", "geld terug",
            "kosteloos", "binnen 24 uur", "binnen een werkdag", "op werkdagen", "opzegbaar", "geen kosten",
            "free", "no obligation", "no credit card", "guarantee", "refund", "cancel anytime", "within 24 hours",
        ]
    }
}

// MARK: - The checks

/// A field a visitor fills in.
struct ConversionField {
    let name: String
    let type: String
    let autocomplete: String?
}

extension Site.Declaring {
    // swiftlint:disable:next function_body_length cyclomatic_complexity
    static func conversion(
        documents: [(href: String, document: HTMLDocument)],
        declared: [String: Site.Page],
        tree: ArtifactTree,
        thresholds: Site.ConversionThresholds,
        report: (Site.DiagnosticRule, String?, String) -> Void,
        apply: (Site.DiagnosticRule, String) -> Void,
        applySite: (Site.DiagnosticRule) -> Void
    ) {
        let brand = profile?.identity.name.value.lowercased()

        // pages that hold a form: a link there is a way to act
        var formPages: Set<String> = []

        // the site's CSS, for rails and animation
        var sheets: Set<String> = []
        for entry in tree.entries where entry.path.rendered(asRootPath: true).hasSuffix(".css") {
            if let bytes = try? tree.uncachedBytes(entry) { sheets.insert(String(decoding: bytes, as: UTF8.self)) }
        }
        for (href, sealed) in documents {
            let document = (try? sealed.unsealed()) ?? sealed
            if locate(document.body).contains(where: { !$0.hidden && $0.element.tag == .form }) {
                formPages.insert(href)
            }
            for element in HTMLWalk.elements(document.head) + HTMLWalk.elements(document.body) where element.tag == .style {
                sheets.insert(HTMLWalk.text(element.children) + raw(element.children).joined())
            }
        }
        let css = sheets.sorted().joined(separator: "\n")
        let sideways = sidewaysClasses(css)
        let ownHost = canonicalBase.host ?? host

        for (href, sealed) in documents {
            guard let page = declared[href], let kind = page.kind, kind.converts else { continue }
            let document = (try? sealed.unsealed()) ?? sealed
            let body = locate(document.body)
            let shown = body.filter { !$0.hidden }
            let main = shown.filter(\.inMain)
            let english = (document.attributes.html.value(for: "lang") ?? "nl").hasPrefix("en")

            func text(_ element: HTMLElement) -> String {
                normalized(HTMLWalk.text(element.children))
            }
            func bare(_ text: String) -> String {
                text.trimmingCharacters(in: CharacterSet.punctuationCharacters.union(.whitespaces).union(.symbols))
            }
            let ids: [String: HTMLElement] = Dictionary(
                body.compactMap { located in located.element.attrs.value(for: "id").map { ($0, located.element) } },
                uniquingKeysWith: { first, _ in first }
            )

            // a way to act: a submit, a link to a form (here or on another
            // page), a call, a mail or a WhatsApp
            func acts(_ element: HTMLElement) -> Bool {
                if element.tag == .button {
                    return element.attrs.value(for: "type") != "button" && element.attrs.value(for: "type") != "reset"
                }
                if element.tag == .input { return element.attrs.value(for: "type") == "submit" }
                guard element.tag == .a, let raw = element.attrs.value(for: "href") else { return false }
                if raw.hasPrefix("tel:") || raw.hasPrefix("mailto:") || raw.contains("wa.me/") { return true }
                let parts = raw.split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false)
                let path = String(parts[0].prefix { $0 != "?" })
                if path.isEmpty || path == href {
                    guard parts.count > 1, let target = ids[String(parts[1])] else { return false }
                    return target.tag == .form || HTMLWalk.elements(target.children).contains { $0.tag == .form }
                }
                return formPages.contains(path) || formPages.contains(path + "/") || formPages.contains(path.replacingOccurrences(of: ".html", with: "/"))
            }

            // sections of main: the opening, then one per h2
            var sections: [[Located]] = [[]]
            for located in main {
                if located.element.tag == .h2 { sections.append([]) }
                sections[sections.count - 1].append(located)
            }
            let opening = sections[0]

            // headline and the line under it
            let h1 = main.first { $0.element.tag == .h1 }.map { text($0.element) } ?? ""
            let sub = opening.drop { $0.element.tag != .h1 }.first { $0.element.tag == .p }.map { text($0.element) } ?? ""
            if !h1.isEmpty {
                apply(.conversionHeadlineBrand, href)
                if let brand, bare(h1) == brand || h1.hasPrefix(brand + " ") || thresholds.welcomes.contains(where: h1.hasPrefix) {
                    report(.conversionHeadlineBrand, href, "the h1 is the brand or a welcome: \"\(h1)\"")
                }
                apply(.conversionHeadlineQuestion, href)
                if h1.hasSuffix("?") || thresholds.questionOpeners.contains(where: { h1.hasPrefix($0 + " ") }) {
                    report(.conversionHeadlineQuestion, href, "the h1 asks a question: \"\(h1)\"")
                }
                apply(.conversionHeadlineSpecific, href)
                if !(h1 + " " + sub).contains(where: \.isNumber) {
                    report(.conversionHeadlineSpecific, href, "no number or timeframe in the h1 or the line under it")
                }
                apply(.conversionHeadlineShort, href)
                let count = words(h1).count
                if count < thresholds.headlineWords {
                    report(.conversionHeadlineShort, href, "the h1 has \(count) words: \"\(h1)\"")
                }
            }

            // headings: buzzwords and labels
            let headings = main.filter { [.h1, .h2, .h3].contains($0.element.tag) }.map { text($0.element) }
            apply(.conversionBuzzwords, href)
            for heading in headings {
                let found = thresholds.buzzwords.filter { heading.contains($0) }
                if !found.isEmpty {
                    report(.conversionBuzzwords, href, "\"\(heading)\": \(found.joined(separator: ", "))")
                }
            }
            apply(.conversionLabelHeadings, href)
            for heading in main.filter({ $0.element.tag == .h2 }).map({ text($0.element) }) where thresholds.labelHeadings.contains(bare(heading)) {
                report(.conversionLabelHeadings, href, "\"\(heading)\" names the section; say what it shows")
            }

            // ways to act and their labels
            let actions = main.filter { acts($0.element) }
            apply(.conversionActionLabels, href)
            for located in actions {
                let label = bare(normalized(accessibleName(located.element) + (located.element.tag == .input ? located.element.attrs.value(for: "value") ?? "" : "")))
                if label.isEmpty { continue }
                if thresholds.actionLabels.contains(label) {
                    report(.conversionActionLabels, href, "\"\(label)\" doesn't say what the visitor gets")
                }
            }
            apply(.conversionHeroAction, href)
            if !opening.contains(where: { acts($0.element) }) {
                report(.conversionHeroAction, href, "nothing to act on before the first h2")
            }
            if sections.count > 1 {
                apply(.conversionCloser, href)
                if !sections[sections.count - 1].contains(where: { acts($0.element) }) {
                    report(.conversionCloser, href, "the last section has no way to act")
                }
                apply(.conversionActionSpread, href)
                var run = 0
                var longest = 0
                for section in sections {
                    run = section.contains(where: { acts($0.element) }) ? 0 : run + 1
                    longest = max(longest, run)
                }
                if longest >= 3 {
                    report(.conversionActionSpread, href, "\(longest) sections in a row without a way to act")
                }
            }

            // proof in the opening: kinds of it
            apply(.conversionHeroProof, href)
            let openingText = opening.map { located in
                located.element.children.compactMap { ($0 as? HTMLText)?.text }.joined(separator: " ")
            }.joined(separator: " ").lowercased()
            let proof = proofKinds(openingText) + (opening.contains { $0.element.tag == .blockquote } ? ["a quote"] : [])
            if proof.count < 2 {
                report(.conversionHeroProof, href, proof.isEmpty ? "no proof before the first h2" : "one kind of proof before the first h2 (\(proof[0])); show two")
            }

            // you over we, in headings and the opening
            apply(.conversionYouWe, href)
            let voice = words((headings + [openingText]).joined(separator: " ").lowercased()).map { bare(String($0)) }
            let you = voice.filter(thresholds.you.contains).count
            let we = voice.filter(thresholds.we.contains).count
            if we >= 3, we > you {
                report(.conversionYouWe, href, "\(we)× wij/ons against \(you)× je/jij in headings and the opening")
            }

            // reading ease of the main text, and long paragraphs
            let mainElement = body.first { $0.element.tag == .main }?.element
            let prose = mainElement.map { mainText($0.children, stopAtH2: false) } ?? ""
            let ease = Self.readingEase(prose, english: english)
            if let ease {
                apply(.conversionReadability, href)
                if ease.score < thresholds.readingEase || ease.sentenceWords > thresholds.sentenceWords {
                    report(.conversionReadability, href, "reading ease \(Int(ease.score.rounded())) (\(english ? "Flesch" : "Flesch–Douma"), \(Int(thresholds.readingEase)) or more), \(String(format: "%.1f", ease.sentenceWords)) words per sentence")
                }
            }
            apply(.conversionParagraphs, href)
            let long = mainElement.map { Self.longParagraphs($0.children, over: thresholds.paragraphWords) } ?? 0
            if long > 0 {
                report(.conversionParagraphs, href, "\(long) paragraph\(long == 1 ? "" : "s") over \(thresholds.paragraphWords) words")
            }

            // forms
            let forms = main.enumerated().filter { $0.element.element.tag == .form }
            if kind != .contact {
                apply(.conversionOnPageForm, href)
                if forms.isEmpty {
                    report(.conversionOnPageForm, href, "no form on the page; its ways to act lead elsewhere")
                }
            }
            for (index, located) in forms {
                let form = located.element
                let formID = form.attrs.value(for: "id") ?? form.attrs.value(for: "name") ?? "a form"
                // the heading before it, or its own first heading
                apply(.conversionFormHeading, href)
                let inside = HTMLWalk.elements(form.children).first { [.h1, .h2, .h3, .legend].contains($0.tag) }
                let before = main[..<index].last { [.h1, .h2, .h3].contains($0.element.tag) }?.element
                if let heading = (inside ?? before).map(text), thresholds.formHeadings.contains(bare(heading)) {
                    report(.conversionFormHeading, href, "\(formID) sits under \"\(heading)\"; say what filling it in gets them")
                }
                // a risk reducer in the form or right around it
                apply(.conversionFormReducer, href)
                let around = normalized(HTMLWalk.text(form.children) + " " + (section(containing: index, in: sections).map { $0.map { HTMLWalk.text($0.element.children) }.joined(separator: " ") } ?? ""))
                if !thresholds.reducers.contains(where: around.contains) {
                    report(.conversionFormReducer, href, "\(formID) says nothing that lowers the risk (gratis, vrijblijvend, …)")
                }
                // fields
                apply(.conversionFormFields, href)
                let fields = Self.fields(form)
                var issues: [String] = []
                if fields.count > thresholds.formFields {
                    issues.append("\(fields.count) fields (\(thresholds.formFields) at most): \(fields.map(\.name).joined(separator: ", "))")
                }
                let names: [String] = fields.map { field in (field.name + " " + (field.autocomplete ?? "")).lowercased() }
                func any(_ needles: [String]) -> Int? {
                    names.firstIndex { name in needles.contains { needle in name.contains(needle) } }
                }
                if any(["given-name", "voornaam", "first"]) != nil, any(["family-name", "achternaam", "last"]) != nil {
                    issues.append("first and last name apart; ask one full name")
                }
                let phone = fields.firstIndex { field in field.type == "tel" } ?? any(["phone", "telefoon"])
                let email = fields.firstIndex { field in field.type == "email" } ?? any(["mail"])
                if let phone, let email, phone < email {
                    issues.append("phone before email; ask the easy fields first")
                }
                for issue in issues {
                    report(.conversionFormFields, href, "\(formID): \(issue)")
                }
            }

            // proof: rails, links away, attribution
            let reviews = body.filter { Self.isReview($0.element) }
            if !reviews.isEmpty {
                apply(.conversionProofCarousel, href)
                var rails: Set<String> = []
                for located in body {
                    let classes = (located.element.attrs.value(for: "class") ?? "").split(separator: " ").map(String.init)
                    let named = classes.first { name in sideways.contains(name) || ["carousel", "slider", "swiper", "slick", "splide", "ticker", "marquee"].contains(where: name.contains) }
                        ?? (located.element.attrs.value(for: "aria-roledescription") == "carousel" ? "carousel" : nil)
                    guard let named else { continue }
                    let holds = Self.reviewCards(located.element.children)
                    if holds > 0 { rails.insert("\(named) holds \(holds) review\(holds == 1 ? "" : "s")") }
                }
                for rail in rails.sorted() {
                    report(.conversionProofCarousel, href, rail + "; lay them out in the open (a wall, \"meer\" on mobile)")
                }
                apply(.conversionProofOffsite, href)
                var away: Set<String> = []
                for review in reviews {
                    for link in HTMLWalk.elements(review.element.children) where link.tag == .a {
                        guard let raw = link.attrs.value(for: "href"), raw.hasPrefix("http"), !raw.contains(ownHost) else { continue }
                        away.insert(shortURL(raw))
                    }
                }
                if !away.isEmpty {
                    report(.conversionProofOffsite, href, "proof links away: \(away.sorted().prefix(3).joined(separator: ", "))")
                }
                if shown.contains(where: { $0.element.tag == .blockquote }) {
                    apply(.conversionProofAttribution, href)
                    let anonymous = Self.anonymousQuotes(document.body)
                    if anonymous > 0 {
                        report(.conversionProofAttribution, href, "\(anonymous) quote\(anonymous == 1 ? "" : "s") without a name beside it")
                    }
                }
            }

            // fake urgency
            apply(.conversionScarcity, href)
            let visible = visibleText(body)
            let urgency = matches(visible, #"((?:nog maar|slechts|only) \d+ (?:plekken|plaatsen|stuks|spots|left|places)|(?:aanbieding|actie|offer) (?:eindigt|ends) (?:over|in))"#)
            let countdowns = body.filter { ($0.element.attrs.value(for: "class") ?? "").contains("countdown") || $0.element.attrs.value(for: "data-countdown") != nil }
            if !urgency.isEmpty || !countdowns.isEmpty {
                report(.conversionScarcity, href, urgency.isEmpty ? "a countdown element" : "\"\(urgency[0])\"")
            }

            // FAQ and steps
            if kind == .home || kind == .service {
                apply(.conversionFAQ, href)
                let faq = headings.contains { heading in thresholds.faqHeadings.contains(where: heading.contains) }
                    || main.filter { $0.element.tag == .details }.count >= 3
                if !faq {
                    report(.conversionFAQ, href, "no FAQ (a heading with \"vragen\" or 3+ <details>)")
                }
            }
            for section in sections.dropFirst() {
                guard let heading = section.first.map({ text($0.element) }),
                      thresholds.stepHeadings.contains(where: heading.contains)
                else { continue }
                apply(.conversionSteps, href)
                let lists = section.filter { $0.element.tag == .ol || $0.element.tag == .ul }
                let items = lists.first.map { list in list.element.children.compactMap { $0 as? HTMLElement }.filter { $0.tag == .li }.count }
                    ?? section.filter { $0.element.tag == .h3 }.count
                if items > 0, !(3...4).contains(items) {
                    report(.conversionSteps, href, "\"\(heading)\" has \(items) steps (3 or 4)")
                }
            }
        }

        // the menu, read from the home page's header
        if let home = documents.first(where: { $0.href == "/" }), declared["/"]?.kind?.converts == true {
            applySite(.conversionNavigation)
            let header = locate(home.document.body).filter { $0.chrome && !$0.hidden && $0.element.tag == .nav }.first
            if let header {
                let items = Self.topLevelLinks(header.element).map { normalized(HTMLWalk.text($0.children)) }.filter { !$0.isEmpty }
                if items.count > thresholds.navigationItems {
                    report(.conversionNavigation, nil, "the menu shows \(items.count) items (\(thresholds.navigationItems) at most)")
                }
                if let home = items.first(where: thresholds.homeLabels.contains) {
                    report(.conversionNavigation, nil, "the menu has \"\(home)\"; the logo goes home")
                }
            }
        }

        // motion: endless animation and parallax
        applySite(.conversionMotion)
        for issue in Self.motion(css) {
            report(.conversionMotion, nil, issue)
        }
    }

    // MARK: - Helpers

    @_spi(Testing)
    public static func sidewaysClassNames(_ css: String) -> Set<String> {
        sidewaysClasses(css)
    }

    @_spi(Testing)
    public static func proofKindNames(_ text: String) -> [String] {
        proofKinds(text.lowercased())
    }

    /// Flesch–Douma of a Dutch text; nil under 100 words.
    @_spi(Testing)
    public static func readingEaseScore(_ text: String) -> Double? {
        readingEase(text, english: false)?.score
    }

    /// Quotes with no name beside them: no cite, footer or figcaption in
    /// the quote, and no author in the card (a figure, or a review or
    /// testimonial block) around it.
    static func anonymousQuotes(
        _ nodes: [any HTMLNode]
    ) -> Int {
        func elements(_ element: HTMLElement) -> [HTMLElement] { HTMLWalk.elements(element.children) }
        func names(_ element: HTMLElement) -> Bool {
            [.cite, .footer, .figcaption].contains(element.tag)
                || (element.attrs.value(for: "class") ?? "").split(separator: " ").contains { token in
                    token.contains("author") || token.hasSuffix("__who") || token.hasSuffix("__by") || token.hasSuffix("__name")
                }
        }
        func card(_ element: HTMLElement) -> Bool {
            element.tag == .figure || element.tag == .article
                || (element.attrs.value(for: "class") ?? "").split(separator: " ").contains { $0.contains("review") || $0.contains("testimonial") }
        }
        var count = 0
        func visit(_ nodes: [any HTMLNode], attributed: Bool) {
            for node in nodes {
                guard let element = node as? HTMLElement else {
                    visit(HTMLWalk.wrapped(node), attributed: attributed)
                    continue
                }
                if element.tag == .template { continue }
                let here = attributed || (card(element) && elements(element).contains(where: names))
                if element.tag == .blockquote, !here, element.attrs.value(for: "cite") == nil, !elements(element).contains(where: names) {
                    count += 1
                }
                visit(element.children, attributed: here)
            }
        }
        visit(nodes, attributed: false)
        return count
    }

    /// Whether an element is a review or testimonial: a quote, or a block
    /// named so (its parts, `review__…`, are not).
    static func isReview(
        _ element: HTMLElement
    ) -> Bool {
        element.tag == .blockquote
            || (element.attrs.value(for: "class") ?? "").split(separator: " ").contains { token in
                !token.contains("__") && (token.contains("review") || token.contains("testimonial"))
            }
    }

    /// Reviews among `nodes`, each counted once (a quote inside a review
    /// card is the same review).
    static func reviewCards(
        _ nodes: [any HTMLNode]
    ) -> Int {
        var count = 0
        func visit(_ nodes: [any HTMLNode]) {
            for node in nodes {
                guard let element = node as? HTMLElement else {
                    visit(HTMLWalk.wrapped(node))
                    continue
                }
                if isReview(element) {
                    count += 1
                    continue
                }
                visit(element.children)
            }
        }
        visit(nodes)
        return count
    }

    /// Paragraphs of the page's own prose over `limit` words: quoted
    /// reviews, chrome and hidden parts left out.
    static func longParagraphs(
        _ nodes: [any HTMLNode],
        over limit: Int
    ) -> Int {
        var count = 0
        func visit(_ nodes: [any HTMLNode]) {
            for node in nodes {
                guard let element = node as? HTMLElement else {
                    visit(HTMLWalk.wrapped(node))
                    continue
                }
                if isReview(element) || [.template, .dialog, .nav, .header, .footer, .script, .style].contains(element.tag) || element.attrs.value(for: "popover") != nil { continue }
                if element.tag == .p, words(HTMLWalk.text(element.children)).count > limit {
                    count += 1
                    continue
                }
                visit(element.children)
            }
        }
        visit(nodes)
        return count
    }

    static func section(
        containing index: Int,
        in sections: [[Located]]
    ) -> [Located]? {
        var offset = 0
        for section in sections {
            if index < offset + section.count { return section }
            offset += section.count
        }
        return nil
    }

    /// The kinds of proof a text names: a rating, a review count, a count of
    /// clients, years of experience.
    static func proofKinds(
        _ text: String
    ) -> [String] {
        var kinds: [String] = []
        if !matches(text, #"(\d[,.]\d\s*(?:/\s*5|van de 5|sterren|stars|★)|★)"#).isEmpty || text.contains("★") {
            kinds.append("a rating")
        }
        if !matches(text, #"(\d[\d.]*\+?\s*(?:reviews|beoordelingen|recensies|google-reviews|ervaringen))"#).isEmpty {
            kinds.append("a review count")
        }
        if !matches(text, #"(\d[\d.]*\+?\s*(?:klanten|honden|eigenaren|hondeneigenaren|cursisten|trajecten|customers|clients|dogs))"#).isEmpty {
            kinds.append("a count")
        }
        if !matches(text, #"(\d+\+?\s*(?:jaar|years))"#).isEmpty {
            kinds.append("years")
        }
        return kinds
    }

    /// Flesch reading ease (English) or Flesch–Douma (Dutch), with the mean
    /// sentence length; nil for text too short to judge.
    static func readingEase(
        _ text: String,
        english: Bool
    ) -> (score: Double, sentenceWords: Double)? {
        let all = words(text)
        guard all.count >= 100 else { return nil }
        let sentences = max(1, text.split(whereSeparator: { ".!?".contains($0) }).filter { words(String($0)).count > 0 }.count)
        let syllables = all.map { syllableCount(String($0), english: english) }.reduce(0, +)
        let perSentence = Double(all.count) / Double(sentences)
        let perWord = Double(syllables) / Double(all.count)
        let score = english
            ? 206.835 - 1.015 * perSentence - 84.6 * perWord
            : 206.84 - 0.93 * perSentence - 77 * perWord
        return (score, perSentence)
    }

    /// Vowel groups; Dutch `ij` counts as one vowel.
    static func syllableCount(
        _ word: String,
        english: Bool
    ) -> Int {
        var lower = word.lowercased().filter(\.isLetter)
        if !english { lower = lower.replacingOccurrences(of: "ij", with: "y") }
        let vowels: Set<Character> = ["a", "e", "i", "o", "u", "y", "à", "á", "è", "é", "ë", "ï", "ö", "ü"]
        var count = 0
        var previous = false
        for character in lower {
            let vowel = vowels.contains(character)
            if vowel && !previous { count += 1 }
            previous = vowel
        }
        if english, lower.hasSuffix("e"), count > 1 { count -= 1 }
        return max(1, count)
    }

    /// The fields a visitor fills in: named, shown, not hidden, honeypots,
    /// buttons or consent boxes; radio groups once.
    static func fields(
        _ form: HTMLElement
    ) -> [ConversionField] {
        var out: [ConversionField] = []
        var seen: Set<String> = []
        func visit(_ nodes: [any HTMLNode], hidden: Bool) {
            for node in nodes {
                guard let element = node as? HTMLElement else {
                    visit(HTMLWalk.wrapped(node), hidden: hidden)
                    continue
                }
                let isHidden = hidden
                    || element.attrs.value(for: "aria-hidden") == "true"
                    || element.attrs.value(for: "hidden") != nil
                    || (element.attrs.value(for: "style") ?? "").replacingOccurrences(of: " ", with: "").contains("display:none")
                if [.input, .select, .textarea].contains(element.tag), !isHidden {
                    let type = element.attrs.value(for: "type") ?? (element.tag == .input ? "text" : "\(element.tag)")
                    let name = element.attrs.value(for: "name") ?? ""
                    let skipped = ["hidden", "submit", "button", "reset", "image", "checkbox"].contains(type)
                        || name.isEmpty
                        || element.attrs.value(for: "tabindex") == "-1"
                    if !skipped, seen.insert(name).inserted {
                        out.append(ConversionField(name: name, type: type, autocomplete: element.attrs.value(for: "autocomplete")))
                    }
                }
                visit(element.children, hidden: isHidden)
            }
        }
        visit(form.children, hidden: false)
        return out
    }

    /// The links of a menu's first level: links not inside a nested list,
    /// popover or disclosure.
    static func topLevelLinks(
        _ nav: HTMLElement
    ) -> [HTMLElement] {
        var out: [HTMLElement] = []
        func visit(_ nodes: [any HTMLNode], lists: Int) {
            for node in nodes {
                guard let element = node as? HTMLElement else {
                    visit(HTMLWalk.wrapped(node), lists: lists)
                    continue
                }
                if element.attrs.value(for: "popover") != nil || element.tag == .template || element.tag == .dialog { continue }
                if element.tag == .details {
                    // the summary is the item; its contents are the next level
                    if let summary = element.children.compactMap({ $0 as? HTMLElement }).first(where: { $0.tag == .summary }) {
                        out.append(summary)
                    }
                    continue
                }
                if element.tag == .a, lists <= 1 { out.append(element) }
                visit(element.children, lists: lists + ((element.tag == .ul || element.tag == .ol) ? 1 : 0))
            }
        }
        visit(nav.children, lists: 0)
        return out
    }

    /// Classes whose CSS rule scrolls sideways or snaps: a rail.
    static func sidewaysClasses(
        _ css: String
    ) -> Set<String> {
        var out: Set<String> = []
        for (selector, body) in cssRules(css) {
            let compact = body.replacingOccurrences(of: " ", with: "")
            guard compact.contains("scroll-snap-type:x") || compact.contains("overflow-x:auto") || compact.contains("overflow-x:scroll") else { continue }
            for name in matches(selector, #"\.([A-Za-z0-9_-]+)"#) {
                out.insert(name)
            }
        }
        return out
    }

    /// Endless animations (outside reduced-motion overrides) and fixed
    /// backgrounds (parallax).
    static func motion(
        _ css: String
    ) -> [String] {
        var out: Set<String> = []
        for (selector, body) in cssRules(css) {
            let lower = body.lowercased()
            if lower.contains("background-attachment") && lower.contains("fixed") {
                out.insert("\(selector.prefix(60)): background-attachment: fixed (parallax)")
            }
            if lower.contains("infinite"), lower.contains("animation"), !lower.contains("spin"), !selector.lowercased().contains("spin"), !selector.lowercased().contains("load") {
                out.insert("\(selector.prefix(60)): an endless animation")
            }
        }
        return out.sorted()
    }

    /// `(selector, declarations)` for the plain rules of `css`, with at-rule
    /// blocks opened (so rules inside `@media` count, except those inside
    /// `prefers-reduced-motion: reduce`, which turn motion off).
    static func cssRules(
        _ css: String
    ) -> [(String, String)] {
        let stripped = css.replacingOccurrences(of: #"/\*[\s\S]*?\*/"#, with: "", options: .regularExpression)
        var out: [(String, String)] = []
        var depth = 0
        var reduced = -1
        var start = stripped.startIndex
        var selector = ""
        var index = stripped.startIndex
        while index < stripped.endIndex {
            let character = stripped[index]
            if character == "{" {
                let head = stripped[start..<index].trimmingCharacters(in: .whitespacesAndNewlines)
                if head.hasPrefix("@") {
                    if head.contains("prefers-reduced-motion"), head.contains("reduce"), reduced < 0 { reduced = depth }
                    depth += 1
                    start = stripped.index(after: index)
                } else {
                    selector = head
                    if let close = stripped[index...].firstIndex(of: "}") {
                        if reduced < 0 {
                            out.append((selector, String(stripped[stripped.index(after: index)..<close])))
                        }
                        index = close
                        start = stripped.index(after: close)
                    }
                }
            } else if character == "}" {
                depth -= 1
                if depth == reduced { reduced = -1 }
                start = stripped.index(after: index)
            }
            index = stripped.index(after: index)
        }
        return out
    }
}
