import AppKit
import SwiftUI

/// Self-tests for the hold-left-⇧ dictionary: the key-state machine (with the ⇧⇧ detector fed the same keys),
/// the event mapping, word boundaries, the coordinator and the definition formatter. Synthetic text only.
enum DictionarySelfTest {
    enum K { case down, downDirty, downMouse, up, typed, click, other }

    /// Replays keys (ms offsets) into both detectors, ticking the hold timer every 10 ms.
    /// Returns (dictionary fired, ⇧⇧ fired, last output).
    static func replay(_ seq: [(K, Double)], delay: Double = 0.35) -> (Int, Int, ShiftHold.Output) {
        var h = ShiftHold(); h.delay = delay
        var d = DoubleTapDetector()
        let t0 = Date()
        var card = 0, rewrite = 0
        var last = ShiftHold.Output.none
        let end = (seq.last?.1 ?? 0) + 1000
        var i = 0
        var ms = 0.0
        while ms <= end {
            while i < seq.count, seq[i].1 <= ms {
                let (k, at) = seq[i]; let t = t0.addingTimeInterval(at / 1000)
                let input: ShiftHold.Input
                switch k {
                case .down: input = .leftDown(clean: true, mouseDown: false)
                case .downDirty: input = .leftDown(clean: false, mouseDown: false)
                case .downMouse: input = .leftDown(clean: true, mouseDown: true)
                case .up: input = .leftUp
                case .typed: input = .typed
                case .click: input = .mouseDown
                case .other: input = .other
                }
                let o = h.feed(input, at: t)
                if o != .none { last = o }
                let tap: DoubleTapDetector.Input = k == .up ? .optionUp : (k == .down || k == .downMouse || k == .downDirty) ? (k == .down ? .optionDown : .other) : .other
                if d.feed(tap, at: t) { rewrite += 1 }
                i += 1
            }
            if h.tick(at: t0.addingTimeInterval(ms / 1000)) {
                card += 1
                d.reset() // what DictionaryLookup.armed() does via DoubleTapMonitor.shift.cancelPending()
            }
            ms += 10
        }
        return (card, rewrite, last)
    }

    static func run() {
        // Key-state machine: (name, keys, delay, card shows?, ⇧⇧ fires?)
        let holdCases: [(String, [(K, Double)], Double, Bool, Bool)] = [
            ("hold left ⇧ 500 ms", [(.down, 0), (.up, 500)], 0.35, true, false),
            ("hold left ⇧, slider at 800 ms, released at 600", [(.down, 0), (.up, 600)], 0.8, false, false),
            ("quick tap", [(.down, 0), (.up, 120)], 0.35, false, false),
            ("typing a capital (⇧ then a letter at 150 ms)", [(.down, 0), (.typed, 150), (.up, 420)], 0.35, false, false),
            ("slow capital (letter at 340 ms, delay 350)", [(.down, 0), (.typed, 340), (.up, 600)], 0.35, false, false),
            ("Shift-click", [(.down, 0), (.click, 100), (.up, 600)], 0.35, false, false),
            ("Shift-drag (button already down)", [(.downMouse, 0), (.up, 900)], 0.35, false, false),
            ("right ⇧ or another modifier held", [(.downDirty, 0), (.up, 900)], 0.35, false, false),
            ("⌘ pressed during the hold", [(.down, 0), (.other, 200), (.up, 900)], 0.35, false, false),
            ("quick ⇧⇧", [(.down, 0), (.up, 80), (.down, 200), (.up, 280)], 0.35, false, true),
            ("quick ⇧⇧ with the slider at its minimum 0.3 s (second press 250 ms): rewrite, no card", [(.down, 0), (.up, 80), (.down, 200), (.up, 450)], 0.3, false, true),
            ("slider at 0.3 s: a 320 ms press is a hold, the tap after it no ⇧⇧", [(.down, 0), (.up, 320), (.down, 450), (.up, 520)], 0.3, true, false),
            // The 2-second default.
            ("default: hold released at 1.9 s", [(.down, 0), (.up, 1900)], 2.0, false, false),
            ("default: hold of 2.0 s (card at 2.0 s)", [(.down, 0), (.up, 2100)], 2.0, true, false),
            ("default: quick ⇧⇧ rewrites, no card", [(.down, 0), (.up, 80), (.down, 200), (.up, 280)], 2.0, false, true),
            ("default: long Shift-click selection (click at 0.4 s, ⇧ held 3 s)", [(.down, 0), (.click, 400), (.up, 3000)], 2.0, false, false),
            ("default: click at 1.9 s during the hold", [(.down, 0), (.click, 1900), (.up, 3000)], 2.0, false, false),
            ("default: Shift-drag started before ⇧, held 3 s", [(.downMouse, 0), (.up, 3000)], 2.0, false, false),
            ("default: capital typed after 1.5 s of ⇧", [(.down, 0), (.typed, 1500), (.up, 2500)], 2.0, false, false),
            ("default: ⇧-scroll for 2.5 s (scroll at 0.3 s)", [(.down, 0), (.other, 300), (.up, 2500)], 2.0, false, false),
            ("default: ⌘ added at 1.8 s (⇧⌘ shortcut)", [(.down, 0), (.other, 1800), (.up, 3000)], 2.0, false, false),
            ("default: hold 2.1 s after typing, held 2.2 s", [(.typed, 0), (.down, 2100), (.up, 4300)], 2.0, true, false),
            ("default: hold, then a quick tap: no ⇧⇧", [(.down, 0), (.up, 2200), (.down, 2300), (.up, 2360)], 2.0, true, false),
            ("hold right after typing (0.2 s)", [(.typed, 0), (.down, 200), (.up, 900)], 0.35, false, false),
            ("hold 1.5 s after typing", [(.typed, 0), (.down, 1500), (.up, 2200)], 0.35, false, false),
            ("hold 2.1 s after typing", [(.typed, 0), (.down, 2100), (.up, 2800)], 0.35, true, false),
            ("hold, then a quick tap: no ⇧⇧", [(.down, 0), (.up, 600), (.down, 700), (.up, 760)], 0.35, true, false),
            ("long hold fires once", [(.down, 0), (.up, 3000)], 0.35, true, false),
        ]
        for (name, seq, delay, card, rewrite) in holdCases {
            let (c, r, _) = replay(seq, delay: delay)
            let ok = (c == (card ? 1 : 0)) && (r == (rewrite ? 1 : 0))
            print("shift-hold \(ok ? "OK" : "FAIL"): \(name) (card \(c)×, ⇧⇧ \(r)×)")
        }
        let outs: [(String, [(K, Double)], ShiftHold.Output)] = [
            ("released after the card: card stays", [(.down, 0), (.up, 500)], .released),
            ("a key after the card: card closes", [(.down, 0), (.typed, 500), (.up, 600)], .cancel),
            ("a click after the card: card closes", [(.down, 0), (.click, 500), (.up, 600)], .cancel),
        ]
        for (name, seq, want) in outs {
            let (_, _, last) = replay(seq)
            print("shift-hold \(last == want ? "OK" : "FAIL"): \(name) (\(last))")
        }

        // Event mapping: left ⇧ (keyCode 56) with its device bit; right ⇧ (60) is "other".
        func flags(_ code: UInt16, _ f: NSEvent.ModifierFlags, raw: UInt = 0) -> NSEvent {
            NSEvent.keyEvent(with: .flagsChanged, location: .zero, modifierFlags: NSEvent.ModifierFlags(rawValue: f.rawValue | raw), timestamp: 0,
                             windowNumber: 0, context: nil, characters: "", charactersIgnoringModifiers: "", isARepeat: false, keyCode: code)!
        }
        let L = DictionaryLookup.leftShiftBit, R = DictionaryLookup.rightShiftBit
        let maps: [(String, ShiftHold.Input?, ShiftHold.Input)] = [
            ("left ⇧ down", DictionaryLookup.input(for: flags(56, .shift, raw: L), mouseButtons: 0), .leftDown(clean: true, mouseDown: false)),
            ("left ⇧ down with a mouse button down", DictionaryLookup.input(for: flags(56, .shift, raw: L), mouseButtons: 1), .leftDown(clean: true, mouseDown: true)),
            ("left ⇧ down while right ⇧ is held", DictionaryLookup.input(for: flags(56, .shift, raw: L | R), mouseButtons: 0), .leftDown(clean: false, mouseDown: false)),
            ("left ⇧ down with ⌘ held", DictionaryLookup.input(for: flags(56, [.shift, .command], raw: L), mouseButtons: 0), .leftDown(clean: false, mouseDown: false)),
            ("left ⇧ up", DictionaryLookup.input(for: flags(56, [], raw: 0), mouseButtons: 0), .leftUp),
            ("right ⇧ down", DictionaryLookup.input(for: flags(60, .shift, raw: R), mouseButtons: 0), .other),
        ]
        let scroll = CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 2, wheel1: 0, wheel2: 5, wheel3: 0).flatMap { NSEvent(cgEvent: $0) }
        let scrollMaps: [(String, ShiftHold.Input?, ShiftHold.Input?)] = [
            ("⇧-scroll (horizontal scrolling) while holding cancels", scroll.flatMap { DictionaryLookup.input(for: $0, holding: true, mouseButtons: 0) }, .other),
            ("scrolling with the card up re-looks-up instead", scroll.flatMap { DictionaryLookup.input(for: $0, holding: false, mouseButtons: 0) }, nil),
        ]
        for (name, got, want) in scrollMaps { print("shift-hold map \(got == want && scroll != nil ? "OK" : "FAIL"): \(name)") }
        for (name, got, want) in maps { print("shift-hold map \(got == want ? "OK" : "FAIL"): \(name)") }

        // Word boundaries.
        func word(_ s: String, _ i: Int) -> String? { WordAt.word(in: s, at: i).map { (s as NSString).substring(with: $0) } }
        let words: [(String, String?, String?)] = [
            ("English word", word("The quiet lantern glowed.", 6), "quiet"),
            ("between words: nothing", word("The quiet lantern", 3), nil),
            ("number: nothing", word("We walked 12 miles", 10), nil),
            ("apostrophe kept", word("They don't know", 7), "don't"),
            ("Chinese word", word("我们今天练习写字。", 4), "练习"),
            ("Korean word", word("저는 학교에 갑니다", 4).map { $0.hasPrefix("학교") ? "학교…" : $0 }, "학교…"),
        ]
        for (name, got, want) in words { print("word-at \(got == want ? "OK" : "FAIL"): \(name) (\(got ?? "nil"))") }
        let sent = WordAt.sentence(in: "First one here. The quiet lantern glowed. Last.", at: 20)
        print("word-at \(sent == "The quiet lantern glowed." ? "OK" : "FAIL"): sentence around the word")

        // Coordinator.
        do {
            var g = SurfaceGate()
            let t = Date().addingTimeInterval(5)
            _ = g.livePopupAllowed(caret: "1:1:0", mouse: .zero, at: t) // baseline
            g.lookup = true
            let a = g.livePopupAllowed(caret: "1:9:0", mouse: CGPoint(x: 90, y: 90), at: t.addingTimeInterval(1))
            let b = g.chipAllowed(selection: "1:2:4", at: t.addingTimeInterval(1))
            g.lookup = false
            let c = g.livePopupAllowed(caret: "1:9:0", mouse: CGPoint(x: 90, y: 90), at: t.addingTimeInterval(2))
            g.begin(.rewrite, at: t.addingTimeInterval(3))
            let d = g.lookupAllowed()
            let cases: [(String, Bool, Bool)] = [
                ("no live popup while the dictionary card is up", a, false),
                ("no ✨ chip while the dictionary card is up", b, false),
                ("live popup again once it's closed", c, true),
                ("no dictionary card over the rewrite card", d, false),
            ]
            for (name, got, want) in cases { print("surfaces \(got == want ? "OK" : "FAIL"): \(name)") }
        }

        // Definition formatter (synthetic entries in the Dictionary's plain-text format).
        let lantern = DictFormat.parse("lantern | ˈlantən | noun 1 a lamp with a clear case that shields the flame: she held the lantern high | a paper lantern • the glass room at the top of a lighthouse. 2 a small turret on a roof, with windows on each side. 3 a third sense here. 4 a fourth sense. PHRASES carry the lantern lead the way. ORIGIN Middle English.", word: "lantern")
        let walk = DictFormat.parse("walk 1 | wɔːk | verb (third singular present walks; past walked) 1 [no object] move at a steady pace by lifting each foot in turn: we walked along the river | they walk to school 2 [with object] go along on foot: she walked the trail.", word: "walked")
        let glee = DictFormat.parse("gleeful | ˈɡliːfʊl | adjective full of bright delight: a gleeful grin. noun a gleeful person: the gleeful ones cheered. DERIVATIVES gleefully adverb", word: "gleeful")
        let zh = DictFormat.parse("灯笼 dēnglong 名 用竹条或铁丝做骨架，外面糊纸或纱的照明用具。挂灯笼 | 红灯笼", word: "灯笼")
        let zh2 = DictFormat.parse("练习 liànxí ①动 反复地做，以求熟练。练习写字 ②名 为巩固所学而安排的作业。做练习", word: "练习")
        let abbr = DictFormat.parse("NIB abbreviation a made-up short form for testing.", word: "NIB")
        let mile = DictFormat.parse("mile | maɪl | noun a unit of length equal to 1,760 yards: we walked 2 miles today", word: "mile")
        let long = DictFormat.parse("word | wɜːd | noun " + String(repeating: "very ", count: 80) + "long", word: "word")
        let fmt: [(String, Bool)] = [
            ("headword and pronunciation", lantern?.headword == "lantern" && lantern?.pronunciation == "ˈlantən"),
            ("first three senses only, more marked", lantern?.senses.count == 3 && lantern?.more == true),
            ("sense: definition, part of speech, first example", lantern?.senses.first == .init(pos: "noun", text: "a lamp with a clear case that shields the flame", example: "she held the lantern high")),
            ("sub-senses after • dropped", lantern?.senses.first?.text.contains("lighthouse") == false),
            ("second sense", lantern?.senses[1].text == "a small turret on a roof, with windows on each side."),
            ("inflected form: the entry's headword, homograph number dropped", walk?.headword == "walk"),
            ("inflections and grammar labels dropped", walk?.senses.first == .init(pos: "verb", text: "move at a steady pace by lifting each foot in turn", example: "we walked along the river")),
            ("two parts of speech", glee?.senses.map { $0.pos ?? "" } == ["adjective", "noun"] && glee?.senses.first?.text == "full of bright delight"),
            ("Chinese: headword, pinyin, 名, definition to 。, first example", zh == DictEntry(headword: "灯笼", pronunciation: "dēnglong", senses: [.init(pos: "名", text: "用竹条或铁丝做骨架，外面糊纸或纱的照明用具。", example: "挂灯笼")], more: false)),
            ("Chinese numbered senses ①②", zh2?.senses.map { $0.pos ?? "" } == ["动", "名"] && zh2?.senses.last?.example == "做练习"),
            ("no pronunciation", abbr?.headword == "NIB" && abbr?.pronunciation == nil && abbr?.senses.first?.pos == "abbreviation"),
            ("numbers in the text aren't sense numbers", mile?.senses.count == 1 && mile?.senses.first?.text == "a unit of length equal to 1,760 yards"),
            ("long sense shortened", (long?.senses.first?.text.count ?? 999) <= DictFormat.maxSenseLength + 1 && long?.senses.first?.text.hasSuffix("…") == true),
            ("empty text: no entry", DictFormat.parse("  ", word: "x") == nil),
            ("Dictionary link", DictFormat.url("go")?.absoluteString == "dict://go" && DictFormat.url("练习")?.absoluteString == "dict://%E7%BB%83%E4%B9%A0"),
        ]
        for (name, ok) in fmt { print("dict-format \(ok ? "OK" : "FAIL"): \(name)") }

        let zhPrompt = MeaningInContext.instruction(wordLanguage: "zh", uiLanguage: "en")
        let enPrompt = MeaningInContext.instruction(wordLanguage: "en", uiLanguage: "en")
        print("dict-meaning \(zhPrompt.contains("English translation") && !enPrompt.contains("translation") ? "OK" : "FAIL"): translation only when the word's language differs from the UI's")
        print("shift-hold \(ShiftHold().delay == 2.0 && Settings.defaultDictionaryHold == 2.0 ? "OK" : "FAIL"): default hold is 2.0 s")
        print("dict-meaning \(UsageFeature.dictionary.label == "Dictionary meaning" ? "OK" : "FAIL"): counted in usage as its own feature")

        // What this Mac's enabled dictionaries answer (information, not a pass/fail).
        for w in ["apple", "went", "学习", "蘋果", "사과"] {
            print("dict-info: \(w) → \(MacDictionary.define(w).map { "entry “\($0.headword)” (\($0.senses.count) senses)" } ?? "no entry")")
        }
    }
}

/// `--render-dictionary DIR`: the card under a boxed word, light and dark, for the PNGs in notes/dictionary.
enum DictRender {
    struct Sample { let name: String; let sentence: String; let word: String; let entry: DictEntry?; var meaning: DictCardModel.Meaning = .idle }

    static func samples() -> [Sample] {
        // Korean: no Korean dictionary is enabled on this Mac, so the layout sample uses a made-up entry.
        let ko = DictEntry(headword: "사과", pronunciation: "sagwa", senses: [
            .init(pos: "명사", text: "사과나무의 열매. 둥글고 붉으며 맛이 새콤달콤하다.", example: "사과 한 개를 깎았다"),
            .init(pos: "명사", text: "자기의 잘못을 인정하고 용서를 빎.", example: nil)], more: false)
        return [
            Sample(name: "en", sentence: "The morning light was ephemeral over the hills.", word: "ephemeral", entry: MacDictionary.define("ephemeral")),
            Sample(name: "en-inflected", sentence: "We went to the market before noon.", word: "went", entry: MacDictionary.define("went")),
            Sample(name: "en-meaning", sentence: "She tried to run the meeting on time.", word: "run", entry: MacDictionary.define("run"),
                   meaning: .done("to manage or be in charge of (the meeting)")),
            Sample(name: "zh", sentence: "我们每天都在学习新的东西。", word: "学习", entry: MacDictionary.define("学习")),
            Sample(name: "ko-sample-entry", sentence: "저는 아침에 사과를 먹었어요.", word: "사과", entry: ko),
            Sample(name: "ko-this-mac", sentence: "저는 아침에 사과를 먹었어요.", word: "사과", entry: MacDictionary.define("사과")),
            Sample(name: "no-entry", sentence: "The flarnishing tool was missing.", word: "flarnishing", entry: MacDictionary.define("flarnishing")),
        ]
    }

    static func run(dir: String) {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        Settings.shared.persist = false
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        DispatchQueue.main.async {
            for s in samples() {
                for dark in [false, true] { render(s, dark: dark, to: "\(dir)/dictionary-\(s.name)-\(dark ? "dark" : "light").png") }
            }
            exit(0)
        }
        app.run()
    }

    static func render(_ s: Sample, dark: Bool, to path: String) {
        let model = DictCardModel()
        model.word = s.word; model.entry = s.entry; model.meaning = s.meaning; model.sentence = s.sentence
        let host = NSHostingView(rootView: DictCardView(m: model))
        let card = host.fittingSize
        let font = NSFont.systemFont(ofSize: 15)
        let text = NSAttributedString(string: s.sentence, attributes: [.font: font, .foregroundColor: NSColor.textColor])
        let textSize = text.size()
        let pad: CGFloat = 16
        let width = max(textSize.width + 2 * pad, card.width + 2 * pad - 10)
        let height = pad + textSize.height + 4 + card.height - 10 + pad
        let root = NSView(frame: NSRect(x: 0, y: 0, width: ceil(width), height: ceil(height)))
        root.wantsLayer = true
        root.layer?.backgroundColor = (dark ? NSColor(white: 0.12, alpha: 1) : NSColor.white).cgColor
        let lineY = height - pad - textSize.height
        let label = NSTextField(labelWithAttributedString: text)
        label.frame = NSRect(x: pad, y: lineY, width: ceil(textSize.width) + 4, height: ceil(textSize.height))
        root.addSubview(label)
        // The word's rect, like the overlay box drawn over the app's text.
        let ns = s.sentence as NSString
        let r = ns.range(of: s.word)
        let before = NSAttributedString(string: ns.substring(to: r.location), attributes: [.font: font]).size().width
        let w = NSAttributedString(string: s.word, attributes: [.font: font]).size().width
        let wordRect = NSRect(x: pad + 2 + before, y: lineY, width: w, height: textSize.height)
        let u = UnderlineView(frame: root.bounds)
        u.styleOverride = "box"
        u.items = [.init(rect: wordRect, kind: "lookup", active: true)]
        root.addSubview(u)
        host.frame = NSRect(x: wordRect.minX - 10, y: lineY - 4 - card.height + 10, width: card.width, height: card.height)
        if host.frame.maxX > root.bounds.maxX { host.frame.origin.x = root.bounds.maxX - card.width }
        if host.frame.minX < 0 { host.frame.origin.x = 0 }
        root.addSubview(host)
        let win = NSWindow(contentRect: NSRect(origin: NSPoint(x: -6000, y: -6000), size: root.frame.size), styleMask: [.borderless], backing: .buffered, defer: false)
        win.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        win.contentView = root
        win.orderFrontRegardless()
        root.layoutSubtreeIfNeeded()
        RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        if let rep = root.bitmapImageRepForCachingDisplay(in: root.bounds) {
            root.cacheDisplay(in: root.bounds, to: rep)
            try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
        }
        win.orderOut(nil)
    }
}
