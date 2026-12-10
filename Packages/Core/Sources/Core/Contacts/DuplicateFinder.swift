import Foundation

/// **같은 사람 후보** (이슈 166 · D-92) — 같은 사람을 두 번 넣었을 수 있는 사람들을 묶음으로 찾는다.
///
/// 근거는 다섯 — 같은 이름(띄어쓰기 · 대소문자 무시) · 한글 ↔ 영문 이름(로마자 표기 · 성 순서 · 성 변형) ·
/// 같은 휴대전화 · 사무실 번호(숫자 8자리 이상) · 같은 메일 · 성 빠진 이름(같은 소속일 때만). 두 사람이 하나라도 맞으면 잇고,
/// 이어진 사람들을 한 묶음으로 낸다(3명이면 한 묶음). **점수로 줄 세우지 않는다** — 근거만 말한다.
/// `distinct` 는 `다른 사람임` 한 쌍의 열쇠(`AcquaintanceSuggestions.pairKey`) — 그 쌍은 잇지 않는다.
/// 파이썬 정답표(`Tools/golden/generate.py` 의 `duplicate_groups`)와 같은 답이어야 한다.
public enum DuplicateFinder {

    public struct Person: Sendable, Equatable {
        public let id: UUID
        public let name: String
        public let organization: String?
        public let phones: [String]
        public let emails: [String]
        /// 영문 이름 칸 (14판 · 이슈 167 · D-93) — 이름이 한글이면 이 칸이 영문 견주기에 쓰인다.
        public let englishName: String?

        public init(id: UUID, name: String, organization: String?, phones: [String], emails: [String], englishName: String? = nil) {
            self.id = id
            self.name = name
            self.englishName = englishName
            self.organization = organization
            self.phones = phones
            self.emails = emails
        }
    }

    /// 근거 — 화면에 그대로 보이는 말. 차례가 곧 보이는 차례다.
    public enum Reason: Int, CaseIterable, Sendable, Comparable {
        case sameName, crossScript, samePhone, sameEmail, givenName

        public var label: String {
            switch self {
            case .sameName: return "같은 이름"
            case .crossScript: return "한글 · 영문 이름"
            case .samePhone: return "같은 번호"
            case .sameEmail: return "같은 메일"
            case .givenName: return "성 빠진 이름 · 같은 소속"
            }
        }

        public static func < (lhs: Reason, rhs: Reason) -> Bool { lhs.rawValue < rhs.rawValue }
    }

    public struct Group: Sendable, Equatable {
        /// 들어온 차례대로.
        public let ids: [UUID]
        public let reasons: [Reason]
    }

    /// 묶음들 — 묶음 안은 들어온 차례, 묶음끼리는 첫 사람의 차례. 부르는 쪽이 등록한 차례로 넣는다.
    /// 모든 쌍을 견주지 않는다 — 열쇠(이름 · 번호 · 메일 · 영문 표기 · 소속 + 이름)가 같은 사람끼리만 (5,000명에서도 가볍게).
    public static func groups(_ people: [Person], distinct: Set<String> = []) -> [Group] {
        let keys = people.map(Keys.init)
        var buckets: [String: [Int]] = [:]
        for (i, key) in keys.enumerated() {
            if !key.nameKey.isEmpty { buckets["n:" + key.nameKey, default: []].append(i) }
            for phone in key.phones { buckets["p:" + phone, default: []].append(i) }
            for email in key.emails { buckets["e:" + email, default: []].append(i) }
            if let latin = key.latin { buckets["l:" + latin, default: []].append(i) }
            if let org = key.organization, let hangul = key.hangul { buckets["g:" + org + "|" + hangul, default: []].append(i) }
        }
        var candidates = Set<Int>()
        func add(_ i: Int, _ j: Int) {
            guard i != j else { return }
            candidates.insert(min(i, j) * people.count + max(i, j))
        }
        for (bucket, list) in buckets where !bucket.hasPrefix("l:") && !bucket.hasPrefix("g:") {
            for x in list.indices { for y in list.indices where y > x { add(list[x], list[y]) } }
        }
        for (i, key) in keys.enumerated() {
            for spelling in key.romanized { for j in buckets["l:" + spelling] ?? [] { add(i, j) } }
            if let org = key.organization, let hangul = key.hangul {
                let syllables = Array(hangul)
                for surnameLength in [1, 2] where syllables.count - surnameLength >= 2 {
                    guard surnames[String(syllables.prefix(surnameLength))] != nil else { continue }
                    let given = String(syllables.suffix(syllables.count - surnameLength))
                    for j in buckets["g:" + org + "|" + given] ?? [] { add(i, j) }
                }
            }
        }

        var parent = Array(people.indices)
        func root(_ i: Int) -> Int {
            var i = i
            while parent[i] != i {
                parent[i] = parent[parent[i]]
                i = parent[i]
            }
            return i
        }
        var links: [(i: Int, j: Int, reasons: [Reason])] = []
        for code in candidates.sorted() {
            let i = code / people.count, j = code % people.count
            guard people[i].id != people[j].id, !distinct.contains(pairKey(people[i].id, people[j].id)) else { continue }
            let reasons = reasonsBetween(keys[i], keys[j])
            guard !reasons.isEmpty else { continue }
            links.append((i, j, reasons))
            let a = root(i), b = root(j)
            if a != b { parent[max(a, b)] = min(a, b) }
        }
        var members: [Int: [Int]] = [:]
        for i in people.indices { members[root(i), default: []].append(i) }
        var reasonsOf: [Int: Set<Reason>] = [:]
        for link in links { reasonsOf[root(link.i), default: []].formUnion(link.reasons) }
        return members.keys.sorted().compactMap { key in
            guard let list = members[key], list.count > 1 else { return nil }
            return Group(ids: list.map { people[$0].id }, reasons: (reasonsOf[key] ?? []).sorted())
        }
    }

    /// 두 사람을 잇는 근거 — 없으면 빈 배열.
    static func reasonsBetween(_ a: Keys, _ b: Keys) -> [Reason] {
        var reasons: [Reason] = []
        if !a.nameKey.isEmpty && a.nameKey == b.nameKey { reasons.append(.sameName) }
        if let latin = b.latin, a.romanized.contains(latin) {
            reasons.append(.crossScript)
        } else if let latin = a.latin, b.romanized.contains(latin) {
            reasons.append(.crossScript)
        }
        if !a.phones.isDisjoint(with: b.phones) { reasons.append(.samePhone) }
        if !a.emails.isDisjoint(with: b.emails) { reasons.append(.sameEmail) }
        if let org = a.organization, org == b.organization, let x = a.hangul, let y = b.hangul,
           isGivenNameOnly(x, of: y) || isGivenNameOnly(y, of: x) {
            reasons.append(.givenName)
        }
        return reasons
    }

    /// `short` 가 `full` 에서 성만 뺀 이름인가 — `하늘` 과 `김하늘` · `남궁하늘`. 이름은 두세 글자.
    static func isGivenNameOnly(_ short: String, of full: String) -> Bool {
        let s = Array(short), f = Array(full)
        guard (2...3).contains(s.count) else { return false }
        for surnameLength in [1, 2] where f.count == s.count + surnameLength {
            let surname = String(f.prefix(surnameLength))
            if String(f.suffix(s.count)) == short && surnames[surname] != nil { return true }
        }
        return false
    }

    public static func pairKey(_ x: UUID, _ y: UUID) -> String {
        let a = x.uuidString, b = y.uuidString
        return a < b ? "\(a)|\(b)" : "\(b)|\(a)"
    }

    /// 한 사람을 견줄 열쇠 — 한 번만 만든다.
    struct Keys {
        let nameKey: String
        /// 빈칸을 뺀 한글 이름(완성형 2 ~ 5자) — 아니면 nil.
        let hangul: String?
        /// 글자만 남긴 소문자 영문 이름(3자 이상) — 아니면 nil.
        let latin: String?
        let phones: Set<String>
        let emails: Set<String>
        /// 빈칸을 뺀 접은 소속 — 비면 nil.
        let organization: String?
        /// 한글 이름의 영문 표기들 — 한 번만 만든다.
        let romanized: Set<String>

        init(_ person: Person) {
            let compact = String(person.name.filter { !$0.isWhitespace })
            nameKey = TextNormalization.folded(compact)
            hangul = DuplicateFinder.hangulName(person.name)
            latin = DuplicateFinder.latinName(person.name) ?? person.englishName.flatMap(DuplicateFinder.latinName)
            phones = Set(person.phones.map { String($0.filter { $0.isASCII && $0.isNumber }) }.filter { $0.count >= 8 })
            emails = Set(person.emails.map { $0.trimmingCharacters(in: .whitespaces).lowercased() }.filter { $0.contains("@") })
            let org = TextNormalization.folded(String((person.organization ?? "").filter { !$0.isWhitespace }))
            organization = org.isEmpty ? nil : org
            romanized = hangul.map(DuplicateFinder.romanizations(of:)) ?? []
        }
    }

    static func hangulName(_ name: String) -> String? {
        let compact = TextNormalization.normalized(name).filter { !$0.isWhitespace }
        let scalars = compact.unicodeScalars
        guard (2...5).contains(scalars.count), scalars.allSatisfy({ (0xAC00...0xD7A3).contains($0.value) }) else { return nil }
        return String(compact)
    }

    static func latinName(_ name: String) -> String? {
        var letters = ""
        for scalar in TextNormalization.normalized(name).unicodeScalars {
            switch scalar {
            case " ", "-", ".", "'", ",": continue
            case "a"..."z": letters.unicodeScalars.append(scalar)
            case "A"..."Z": letters += String(scalar).lowercased()
            default: return nil
            }
        }
        return letters.count >= 3 ? letters : nil
    }

    // MARK: 명함의 영문 이름

    /// 명함 줄에서 한글 이름 `name` 의 영문 표기를 찾는다 (이슈 167 · D-93) — `김하늘 Haneul Kim` · `Seo-jun Lee` · `JEONG MINSEO`.
    /// 빈칸으로 가른 낱말 가운데 영문 낱말이 1 ~ 3개 이어진 토막을 보고, 글자만 남긴 소문자가 그 이름의 로마자 표기 하나와 같으면 그 토막.
    /// 로마자 표기와 맞아야 하므로 회사 이름 · 직함 같은 영문은 걸리지 않는다. 이름이 한글이 아니면 nil.
    public static func englishName(in lines: [String], for name: String) -> String? {
        guard let hangul = hangulName(name) else { return nil }
        let spellings = romanizations(of: hangul)
        guard !spellings.isEmpty else { return nil }
        for line in lines {
            let tokens = TextNormalization.normalized(line).split(whereSeparator: { $0.isWhitespace }).map(String.init)
            for start in tokens.indices {
                var run: [String] = []
                for token in tokens[start...].prefix(3) {
                    guard isLatinToken(token) else { break }
                    run.append(token)
                    let joined = run.joined(separator: " ")
                    if let latin = latinName(joined), spellings.contains(latin) {
                        return joined.trimmingCharacters(in: CharacterSet(charactersIn: ",."))
                    }
                }
            }
        }
        return nil
    }

    /// 영문 글자(대소문자) · 붙임표 · 마침표 · 작은따옴표 · 쉼표로만 된 낱말, 글자 하나 이상.
    static func isLatinToken(_ token: String) -> Bool {
        var letters = 0
        for scalar in token.unicodeScalars {
            switch scalar {
            case "a"..."z", "A"..."Z": letters += 1
            case "-", ".", "'", ",": continue
            default: return false
            }
        }
        return letters > 0
    }

    // MARK: 로마자 표기

    /// 한글 이름을 영문으로 적을 수 있는 꼴들 — 성 + 이름 · 이름 + 성, 빈칸 · 붙임표 없이 소문자.
    /// 이름은 글자마다 국어의 로마자 표기법에 흔한 변형(ㄱ g/k · ㄷ d/t · ㅂ b/p · ㄹ r/l · ㅓ eo/u/o · ㅜ u/oo · ㅡ eu/u · ㅣ i/ee …)을 더한다.
    /// 성은 흔한 표기표(`surnames`)를 먼저 쓴다 — 이 Lee · 박 Park · 최 Choi 는 규칙으로 나오지 않는다.
    public static func romanizations(of hangul: String) -> Set<String> {
        let syllables = Array(hangul)
        guard syllables.count >= 2 else { return [] }
        var splits: [(surname: [String], given: [Character])] = []
        if syllables.count >= 3, let two = surnames[String(syllables.prefix(2))] {
            splits.append((two, Array(syllables.dropFirst(2))))
        }
        let one = String(syllables[0])
        splits.append((surnames[one] ?? syllableVariants(syllables[0]), Array(syllables.dropFirst())))
        var result = Set<String>()
        for split in splits {
            var givens = [""]
            for syllable in split.given {
                let variants = syllableVariants(syllable)
                givens = givens.flatMap { head in variants.map { head + $0 } }
            }
            for surname in split.surname {
                for given in givens {
                    result.insert(surname + given)
                    result.insert(given + surname)
                }
            }
        }
        return result
    }

    static let initials = ["g", "kk", "n", "d", "tt", "r", "m", "b", "pp", "s", "ss", "", "j", "jj", "ch", "k", "t", "p", "h"]
    static let medials = ["a", "ae", "ya", "yae", "eo", "e", "yeo", "ye", "o", "wa", "wae", "oe", "yo", "u", "wo", "we", "wi", "yu", "eu", "ui", "i"]
    static let finals = ["", "k", "k", "k", "n", "n", "n", "t", "l", "k", "m", "l", "l", "l", "p", "l", "m", "p", "p", "t", "t", "ng", "t", "t", "k", "t", "p", "t"]
    static let initialAlternatives: [String: [String]] = ["g": ["k"], "d": ["t"], "b": ["p"], "r": ["l"]]
    static let medialAlternatives: [String: [String]] = [
        "eo": ["u", "o"], "yeo": ["yu", "yo", "you"], "u": ["oo"], "yu": ["yoo"], "eu": ["u"], "ui": ["ee", "i"], "i": ["ee"], "oe": ["oi"],
    ]

    /// 한 글자의 표기들 — 표준 표기가 맨 앞. `시` 는 `shi` 도.
    static func syllableVariants(_ syllable: Character) -> [String] {
        guard let scalar = syllable.unicodeScalars.first, syllable.unicodeScalars.count == 1,
              (0xAC00...0xD7A3).contains(scalar.value) else { return [String(syllable).lowercased()] }
        let code = Int(scalar.value) - 0xAC00
        let initial = initials[code / 588], medial = medials[(code % 588) / 28], final = finals[code % 28]
        var heads = [initial] + (initialAlternatives[initial] ?? [])
        if initial == "s" && medial == "i" { heads.append("sh") }
        var vowels = [medial] + (medialAlternatives[medial] ?? [])
        // `우` 는 woo 로 흔히 적는다 (현우 Hyunwoo).
        if initial.isEmpty && medial == "u" { vowels += ["woo", "wu"] }
        var result: [String] = []
        for head in heads {
            for vowel in vowels {
                let text = head + vowel + final
                if !result.contains(text) { result.append(text) }
            }
        }
        return result
    }

    /// 흔한 성의 영문 표기 — 파이썬 정답표와 같은 표.
    static let surnames: [String: [String]] = [
        "김": ["kim", "gim"], "이": ["lee", "yi", "rhee", "i", "rhie"], "박": ["park", "pak", "bak"],
        "최": ["choi", "choe"], "정": ["jung", "jeong", "chung", "joung"], "강": ["kang", "gang"],
        "조": ["cho", "jo", "joe"], "윤": ["yoon", "yun"], "장": ["jang", "chang"], "임": ["lim", "im", "yim"],
        "한": ["han"], "오": ["oh", "o"], "서": ["seo", "suh", "so"], "신": ["shin", "sin"], "권": ["kwon", "gwon"],
        "황": ["hwang"], "안": ["ahn", "an"], "송": ["song"], "류": ["ryu", "yoo", "yu", "ryoo"], "유": ["yoo", "yu"],
        "전": ["jeon", "jun", "chun", "chon"], "홍": ["hong"], "고": ["ko", "go", "koh"], "문": ["moon", "mun"],
        "양": ["yang"], "손": ["son", "sohn"], "배": ["bae", "pae"], "백": ["baek", "paik", "baik"],
        "허": ["heo", "hur", "huh"], "남": ["nam"], "심": ["shim", "sim"], "노": ["noh", "no", "roh"], "하": ["ha"],
        "곽": ["kwak", "gwak"], "성": ["sung", "seong"], "차": ["cha"], "주": ["joo", "ju", "chu"], "우": ["woo", "u"],
        "구": ["koo", "ku", "gu"], "나": ["na", "ra"], "민": ["min"], "진": ["jin", "chin"], "지": ["ji", "chi"],
        "엄": ["eom", "um", "uhm"], "채": ["chae"], "원": ["won"], "천": ["cheon", "chun"], "방": ["bang"],
        "공": ["kong", "gong"], "현": ["hyun", "hyeon"], "함": ["ham"], "변": ["byun", "byeon"], "염": ["yeom", "yum"],
        "여": ["yeo", "yu", "yoh"], "추": ["choo", "chu"], "도": ["do", "doh"], "소": ["so"], "석": ["seok", "suk"],
        "선": ["sun", "seon"], "설": ["seol", "sul"], "마": ["ma"], "길": ["gil", "kil"], "연": ["yeon", "yun"],
        "위": ["wi", "wee"], "표": ["pyo"], "명": ["myung", "myeong"], "기": ["ki", "gi"], "반": ["ban", "pan"],
        "라": ["ra", "la"], "왕": ["wang"], "금": ["keum", "geum", "kum"], "옥": ["ok"], "육": ["yuk", "yook"],
        "인": ["in"], "맹": ["maeng"], "제": ["je", "jae"], "모": ["mo"], "탁": ["tak"], "국": ["kook", "guk"],
        "남궁": ["namgung", "namkoong"], "제갈": ["jegal"], "선우": ["sunwoo", "seonwoo"], "황보": ["hwangbo"],
        "독고": ["dokgo"], "사공": ["sagong"],
    ]
}
