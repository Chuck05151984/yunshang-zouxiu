import Foundation

/// 线上还没升到 1.1b 时，广场用这三团横店示例，字段和 PR #40 种子数据一致。
enum BuddySampleData {
    static let fallbackNotice = "线上暂未开放搭子广场，以下为横店示例拼拍团。连上服务后可加入或发起拼拍。"

    static let groups: [BuddyGroupDetail] = [
        makeDetail(
            id: "buddy-demo-qinwang",
            groupNo: "PTDEMO01",
            initiator: "阿*",
            lookNumber: "01",
            lookName: "齐胸春罗",
            imageName: "look-01",
            spot: "秦王宫",
            date: "2026-12-28",
            session: TravelSession.morning,
            target: 2,
            current: 1,
            solo: 1280,
            buddyTotal: 2160,
            requirements: "希望一起拍唐风夜景前的清晨光线，妆造可互相帮忙整理发饰。",
            status: BuddyGroupStatus.recruiting,
            members: [
                BuddyMemberPublic(role: BuddyMemberRole.initiator, displayName: "阿*", status: BuddyMemberStatus.joined, joinedAt: "2026-12-21T00:00:00Z")
            ]
        ),
        makeDetail(
            id: "buddy-demo-mingqing",
            groupNo: "PTDEMO02",
            initiator: "小*",
            lookNumber: "02",
            lookName: "翠色临风",
            imageName: "look-02",
            spot: "明清宫苑",
            date: "2026-12-29",
            session: TravelSession.sunset,
            target: 2,
            current: 2,
            solo: 1180,
            buddyTotal: 1980,
            requirements: "明制成片，想找一位能接受日落场的搭子。",
            status: BuddyGroupStatus.full,
            members: [
                BuddyMemberPublic(role: BuddyMemberRole.initiator, displayName: "小*", status: BuddyMemberStatus.joined, joinedAt: "2026-12-21T00:00:00Z"),
                BuddyMemberPublic(role: BuddyMemberRole.member, displayName: "清*", status: BuddyMemberStatus.joined, joinedAt: "2026-12-21T00:10:00Z")
            ]
        ),
        makeDetail(
            id: "buddy-demo-qingming",
            groupNo: "PTDEMO03",
            initiator: "晚*",
            lookNumber: "03",
            lookName: "宋韵清浅",
            imageName: "look-03",
            spot: "清明上河图",
            date: "2026-12-30",
            session: TravelSession.morning,
            target: 3,
            current: 1,
            solo: 1080,
            buddyTotal: 1860,
            requirements: "宋制清浅风格，三人同行更好出片。",
            status: BuddyGroupStatus.recruiting,
            members: [
                BuddyMemberPublic(role: BuddyMemberRole.initiator, displayName: "晚*", status: BuddyMemberStatus.joined, joinedAt: "2026-12-21T00:00:00Z")
            ]
        )
    ]

    static func filtered(shootDate: String?, scenicSpot: String?, session: String?) -> [BuddyGroupCard] {
        groups.map(\.card).filter { card in
            if let shootDate, !shootDate.isEmpty, card.shootDate != shootDate { return false }
            if let scenicSpot, !scenicSpot.isEmpty, scenicSpot != "全部", card.scenicSpot != scenicSpot { return false }
            if let session, !session.isEmpty, session != "全部", card.session != session { return false }
            return card.status == BuddyGroupStatus.recruiting || card.status == BuddyGroupStatus.full
        }
    }

    static func detail(id: String) -> BuddyGroupDetail? {
        groups.first { $0.id == id || $0.card.groupNo == id }
    }

    static func shareText(for card: BuddyGroupCard) -> String {
        let remain = max(0, card.targetSize - card.currentSize)
        return """
        【云裳走秀·横店约拍搭子】\(card.initiatorName) 正在招募拼拍搭子。造型「\(card.displayLookName)」，\(card.shootDate) 去 \(card.scenicSpot)，\(card.displaySessionLabel)。拼拍单人价 ¥\(card.buddyPrice)，比单人约拍立省 ¥\(card.savings)。目标 \(card.targetSize) 人，目前 \(card.currentSize) 人，还差 \(remain) 人。\(card.requirements) 招募口令：\(card.groupNo)
        #横店汉服约拍 #找约拍搭子
        """
    }

    static func lookPrice(number: String) -> (solo: Int, buddyTotal: Int, perPerson: Int, savings: Int, imageName: String, name: String) {
        switch number {
        case "01": return (1280, 2160, 1080, 200, "look-01", "齐胸春罗")
        case "02": return (1180, 1980, 990, 190, "look-02", "翠色临风")
        case "03": return (1080, 1860, 930, 150, "look-03", "宋韵清浅")
        case "04": return (1380, 2360, 1180, 200, "look-04", "马面秋声")
        case "05": return (1480, 2560, 1280, 200, "look-05", "窄袖晚风")
        case "06": return (2280, 3980, 1990, 290, "look-06", "凤冠仪成")
        default:
            let look = SampleData.homeRunwayLooks.first { $0.number == number }
            let solo = look?.soloPrice ?? look?.startingPrice ?? 0
            return (solo, solo * 2, solo, 0, look?.imageName ?? "look-01", look?.name ?? "横店约拍")
        }
    }

    private static func makeDetail(
        id: String,
        groupNo: String,
        initiator: String,
        lookNumber: String,
        lookName: String,
        imageName: String,
        spot: String,
        date: String,
        session: TravelSession,
        target: Int,
        current: Int,
        solo: Int,
        buddyTotal: Int,
        requirements: String,
        status: String,
        members: [BuddyMemberPublic]
    ) -> BuddyGroupDetail {
        let perPerson = buddyTotal / 2
        let savings = max(0, solo - perPerson)
        let remain = max(0, target - current)
        let card = BuddyGroupCard(
            id: id,
            groupNo: groupNo,
            initiatorName: initiator,
            lookNumber: lookNumber,
            lookName: lookName,
            scenicSpot: spot,
            shootDate: date,
            session: session.rawValue,
            sessionLabel: session.label,
            targetSize: target,
            currentSize: current,
            remainSlots: remain,
            buddyPrice: perPerson,
            savings: savings,
            requirements: requirements,
            status: status,
            createdAt: "2026-12-21T00:00:00Z",
            priceDetail: BuddyPriceDetail(
                soloPrice: solo,
                buddyPrice: perPerson,
                savings: savings,
                note: "拼拍价按双人同行价格折成单人价，不含可选加项和酒店上门妆造加价。"
            ),
            share: BuddyShareCard(
                title: "\(lookName) · \(spot) 约拍搭子",
                highlights: [spot, session.label, "还差 \(remain) 人", "每人立省 ¥\(savings)"],
                slogan: "横店拼拍 \(groupNo)，\(date) \(session.label)，一起拍\(lookName)",
                shareText: ""
            )
        )
        let meet = session == .morning ? "05:40" : "13:10"
        let depart = session == .morning ? "06:10" : "13:40"
        let shoot = session == .morning ? "06:30" : "14:00"
        let back = session == .morning ? "10:30" : "18:00"
        return BuddyGroupDetail(
            card: card,
            lookSnapshot: [
                "编号": .string(lookNumber),
                "名称": .string(lookName),
                "模特图片": .string(imageName),
                "单人价格": .int(solo),
                "双人同行价格": .int(buddyTotal),
                "拼拍单人价": .int(perPerson),
                "每人立省": .int(savings)
            ],
            members: members,
            meetTime: meet,
            studioHub: "横店示例妆造工作室",
            studioAddress: "横店景区附近示例妆造工作室（示例地址）",
            photographer: "",
            shuttleNote: "景区接驳车往返妆造工作室与拍摄景点",
            timeline: [
                TravelTimelineStep(name: "妆造集合", time: meet),
                TravelTimelineStep(name: "出发去景区", time: depart),
                TravelTimelineStep(name: "黄金光线开拍", time: shoot),
                TravelTimelineStep(name: "返回工作室", time: back)
            ]
        )
    }
}

/// 记下当前手机号加入过哪些团。详情接口不返回原始手机号，退出和「已加入」靠这里判断。
enum BuddyMembershipStore {
    private static let key = "yunshang.buddy.memberships"

    static func markJoined(groupID: String, phone: String) {
        var map = load()
        var ids = Set(map[phone] ?? [])
        ids.insert(groupID)
        map[phone] = Array(ids)
        save(map)
    }

    static func markLeft(groupID: String, phone: String) {
        var map = load()
        var ids = Set(map[phone] ?? [])
        ids.remove(groupID)
        map[phone] = Array(ids)
        save(map)
    }

    static func hasJoined(groupID: String, phone: String) -> Bool {
        (load()[phone] ?? []).contains(groupID)
    }

    static func clear(phone: String) {
        var map = load()
        map[phone] = []
        save(map)
    }

    private static func load() -> [String: [String]] {
        UserDefaults.standard.dictionary(forKey: key) as? [String: [String]] ?? [:]
    }

    private static func save(_ map: [String: [String]]) {
        UserDefaults.standard.set(map, forKey: key)
    }
}
