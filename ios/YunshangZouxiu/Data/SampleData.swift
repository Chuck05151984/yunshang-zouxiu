import Foundation

/// 第一版示例数据，集中放在这一个文件里。页面不要各自再写一份。
/// 名称和价格都是示例，以后换成服务端数据时删掉这里的内容，接口名称不变。
enum SampleData {
    static let homeRunwayLooks: [RunwayLook] = catalog.map(\.look)

    /// 体验套餐。名称、包含项目、时长、场景、起步价按套餐产品说明的四套示例。
    /// 列表上两行说明按改版附图，和上面的原文放在一起，避免再写一份不一样的价格。
    /// 详情上的一句简介，用这里已经有的包含项目和场景来写，不另起价格。
    /// 图片先用首页造型图：基础用翠色，雅集用齐胸，旅拍用马面秋声，仪式用凤冠仪成。
    static let experiencePackages: [ExperiencePackage] = [
        ExperiencePackage(
            id: "package-basic",
            number: "01",
            name: "基础体验",
            seriesLabel: "日常",
            category: .daily,
            includedItems: "服装＋基础妆造",
            includedLine: "服装、基础妆造",
            duration: "3 小时",
            scene: "日常、逛街",
            detailLine: "3 小时，适合逛街",
            summary: "服装和基础妆造一起准备，适合日常或逛街。",
            startingPrice: 298,
            isFullyBooked: false,
            imageName: "look-02"
        ),
        ExperiencePackage(
            id: "package-gathering",
            number: "02",
            name: "雅集体验",
            seriesLabel: "雅集",
            category: .daily,
            includedItems: "服装＋妆造＋发型",
            includedLine: "服装、妆造、发型",
            duration: "4 小时",
            scene: "园林、古镇",
            detailLine: "4 小时，园林或古镇",
            summary: "服装、妆造和发型一起准备，适合园林或古镇。",
            startingPrice: 498,
            isFullyBooked: false,
            imageName: "look-01"
        ),
        ExperiencePackage(
            id: "package-travel",
            number: "03",
            name: "全套旅拍",
            seriesLabel: "旅拍",
            category: .travel,
            includedItems: "服装＋妆造＋发型＋跟拍",
            includedLine: "服装、妆造、发型、跟拍",
            duration: "1 天",
            scene: "景区旅拍",
            detailLine: "1 天，景区拍摄",
            summary: "服装、妆造、发型和跟拍一起准备，适合景区旅拍。",
            startingPrice: 898,
            isFullyBooked: false,
            imageName: "look-04"
        ),
        ExperiencePackage(
            id: "package-ceremony",
            number: "04",
            name: "仪式礼服",
            seriesLabel: "仪式",
            category: .ceremony,
            includedItems: "仪式礼服＋专属妆造＋全程跟拍",
            includedLine: "仪式礼服、专属妆造、跟拍",
            duration: "1 天",
            scene: "婚礼、成人礼、节日",
            detailLine: "婚礼、成人礼、节日",
            summary: "仪式礼服、专属妆造和全程跟拍一起准备，适合婚礼、成人礼或节日。",
            startingPrice: 1680,
            isFullyBooked: false,
            imageName: "look-06"
        )
    ]

    /// 仪式专区设计图上的三行。起步价都读上面的「仪式礼服」，不另写 1,680。
    /// 照片是设计图里的三张，不替换首页和套餐正在用的造型图。
    /// 缩略图 92×112。竖直裁切按设计图：婚服 28%，成人礼 8%，节日 18%。
    /// 三行「查看」都打开这一套仪式礼服，不另做详情。
    static let ceremonyOfferings: [CeremonyOffering] = [
        CeremonyOffering(
            id: "ceremony-wedding",
            number: "01",
            zone: .wedding,
            name: "仪式礼服",
            detail: "仪式礼服、专属妆造、全程跟拍\n适合婚礼",
            startingPrice: ceremonyStartingPrice,
            imageName: "p-rite",
            imageFocusY: 0.28,
            packageID: CeremonyOffering.sharedPackageID
        ),
        CeremonyOffering(
            id: "ceremony-coming-of-age",
            number: "02",
            zone: .comingOfAge,
            name: "成人礼礼服",
            detail: "高价款，含专属妆造\n可加全程跟拍",
            startingPrice: ceremonyStartingPrice,
            imageName: "model-red",
            imageFocusY: 0.08,
            packageID: CeremonyOffering.sharedPackageID
        ),
        CeremonyOffering(
            id: "ceremony-festival",
            number: "03",
            zone: .festival,
            name: "节日礼服",
            detail: "定制款，含专属妆造\n可加全程跟拍",
            startingPrice: ceremonyStartingPrice,
            imageName: "r5",
            imageFocusY: 0.18,
            packageID: CeremonyOffering.sharedPackageID
        )
    ]

    /// 成人礼和节日的示例价，跟仪式礼服是同一个数。
    private static var ceremonyStartingPrice: Int {
        experiencePackages.first { $0.id == CeremonyOffering.sharedPackageID }?.startingPrice ?? 0
    }

    /// 合作地点。三个城市各三行，都是示例名称，不是真实店名。
    /// 杭州的三行按设计图。乌镇、横店文档没有具体地点，名称仍是示例口吻，用来区分当前城市。
    /// 照片三张：景区 p-travel 裁在 35%，酒店 p-gather 裁在 20%，旅拍点 r8 裁在 40%。同一类三个城市共用。
    /// 可约套餐只引用已有套餐编号，价格到那些套餐的起步价去读。
    static let partnerPlaces: [PartnerPlace] = makePartnerPlaces()

    static func partnerPlaces(in city: PartnerCity) -> [PartnerPlace] {
        partnerPlaces.filter { $0.city == city && $0.status == .active }
    }

    static func partnerPlaceDetail(id: String) -> PartnerPlaceDetail? {
        guard let place = partnerPlaces.first(where: { $0.id == id && $0.status == .active }) else {
            return nil
        }
        let packages = place.packageIDs.compactMap { partnerPackageLine(id: $0) }
        return PartnerPlaceDetail(
            placeID: place.id,
            name: place.name,
            selectableSpots: place.selectableSpots,
            supportsHotelDelivery: place.supportsHotelDelivery,
            packages: packages
        )
    }

    /// 设计图上雅集旁边是「园林或古镇」，旅拍旁边是「景区拍摄」。
    /// 这两句已经在套餐说明里，取逗号后面的短句，不另写一套，也不另写价格。
    private static func partnerPackageLine(id: String) -> PartnerPlacePackageLine? {
        guard let package = experiencePackages.first(where: { $0.id == id }) else { return nil }
        return PartnerPlacePackageLine(
            packageID: package.id,
            name: package.name,
            scene: placePackageScene(package),
            startingPrice: package.startingPrice
        )
    }

    private static func placePackageScene(_ package: ExperiencePackage) -> String {
        let parts = package.detailLine.split(separator: "，", maxSplits: 1, omittingEmptySubsequences: false)
        if parts.count == 2 {
            let scene = parts[1].trimmingCharacters(in: .whitespaces)
            if !scene.isEmpty { return String(scene) }
        }
        return package.scene
    }

    private static func makePartnerPlaces() -> [PartnerPlace] {
        let cities: [(PartnerCity, String, [String])] = [
            (.hangzhou, "示例", ["示例景点一", "示例景点二"]),
            (.wuzhen, "乌镇示例", ["示例景点三", "示例景点四"]),
            (.hengdian, "横店示例", ["示例景点五", "示例景点六"])
        ]
        return cities.flatMap { item in
            let (city, namePrefix, spots) = item
            return partnerRows(city: city, namePrefix: namePrefix, spots: spots)
        }
    }

    /// 景区可约雅集体验、全套旅拍。酒店支持送到酒店，可约基础体验、雅集体验。
    /// 旅拍点不支持送到酒店，可约全套旅拍、雅集体验。
    private static func partnerRows(city: PartnerCity, namePrefix: String, spots: [String]) -> [PartnerPlace] {
        [
            PartnerPlace(
                id: "place-\(city.sampleCode)-scenic",
                city: city,
                number: "01",
                kind: .scenic,
                name: "\(namePrefix)景区",
                rowNote: "可选取景点",
                imageName: "p-travel",
                imageFocusY: 0.35,
                supportsHotelDelivery: false,
                selectableSpots: spots,
                packageIDs: ["package-gathering", "package-travel"],
                status: .active
            ),
            PartnerPlace(
                id: "place-\(city.sampleCode)-hotel",
                city: city,
                number: "02",
                kind: .hotel,
                name: "\(namePrefix)酒店",
                rowNote: "支持送到酒店",
                imageName: "p-gather",
                imageFocusY: 0.20,
                supportsHotelDelivery: true,
                selectableSpots: [],
                packageIDs: ["package-basic", "package-gathering"],
                status: .active
            ),
            PartnerPlace(
                id: "place-\(city.sampleCode)-photo",
                city: city,
                number: "03",
                kind: .photoSpot,
                name: "\(namePrefix)旅拍点",
                rowNote: "当地可约旅拍",
                imageName: "r8",
                imageFocusY: 0.40,
                supportsHotelDelivery: false,
                selectableSpots: [],
                packageIDs: ["package-travel", "package-gathering"],
                status: .active
            )
        ]
    }

    /// 四套详情用同一组可选加项。名称和价格按已确认的设计图，不另起一套。
    static let packageAddOns: [PackageAddOn] = [
        PackageAddOn(id: "addon-follow", name: "加跟拍 1 小时", price: 300),
        PackageAddOn(id: "addon-accessory", name: "加配饰", price: 40),
        PackageAddOn(id: "addon-extra-look", name: "加换一套造型", price: 150)
    ]

    /// 我的订单设计图上原来的三笔。列表照片不另做，用对应套餐在列表和详情里已经在用的那张。
    /// 全套旅拍这一笔的详情改用设计图里的双人实景，联系人和地址也按那张设计图记下。
    /// 送到家里，不用预约下单里的酒店前台地址。另外两笔没有单独记下联系人和地址，传 nil。
    /// 这次打开应用里提交的预约不写进这里，另记在提交结果里，打开订单时排在这三笔上面。
    static let myOrders: [GuestOrder] = [
        GuestOrder(
            orderNumber: "YS2026121201",
            packageID: "package-gathering",
            packageName: "雅集体验",
            imageName: packageImageName(id: "package-gathering", fallback: "look-01"),
            detailImageName: nil,
            detailLine: packageDetailLine(id: "package-gathering"),
            dateLabel: "12 月 14 日",
            timeLabel: "10:00–14:00",
            size: "M",
            delivery: .hotel,
            contactName: nil,
            address: nil,
            packageFee: 498,
            status: .reserved,
            depositAmount: 200,
            depositStatus: .collected,
            justSubmitted: false
        ),
        GuestOrder(
            orderNumber: "YS2026120803",
            packageID: "package-travel",
            packageName: "全套旅拍",
            imageName: packageImageName(id: "package-travel", fallback: "look-04"),
            detailImageName: "p-travel",
            detailLine: packageDetailLine(id: "package-travel"),
            dateLabel: "12 月 8 日",
            timeLabel: "全天",
            size: "S",
            delivery: .home,
            contactName: OrderBookingText.designContact,
            address: OrderBookingText.designAddress,
            packageFee: 898,
            status: .awaitingReturn,
            depositAmount: 300,
            depositStatus: .pendingRefund,
            justSubmitted: false
        ),
        GuestOrder(
            orderNumber: "YS2026112802",
            packageID: "package-ceremony",
            packageName: "仪式礼服",
            imageName: packageImageName(id: "package-ceremony", fallback: "look-06"),
            detailImageName: nil,
            detailLine: packageDetailLine(id: "package-ceremony"),
            dateLabel: "11 月 28 日",
            timeLabel: "09:00–18:00",
            size: "M",
            delivery: .storePickup,
            contactName: nil,
            address: nil,
            packageFee: 1680,
            status: .completed,
            depositAmount: 500,
            depositStatus: .refunded,
            justSubmitted: false
        )
    ]

    /// 登录页预先填上的手机号，只有数字。页面上显示成「138 0000 2610」。
    /// 和「我的」里遮住的 138****2610 是同一个号。客人可以改成别的 11 位手机号。
    static let sampleLoginPhone = "13800002610"

    /// 苹果审核演示验证码。线上短信接口还没升级时，演示号仍可用这一组登录。
    static let sampleVerificationCode = "123456"

    /// 「我的」上的示例客人。查看「我的」这一版不要求登录，打开就显示她。
    static let guestProfile = GuestProfile(
        nickname: "林晚",
        maskedPhone: "138****2610"
    )

    /// 收货地址页刚打开的两条示例。「我的」上刚打开的个数读这一份的条数。
    /// 这次打开应用里改过的地址另记在内存里，不改这一份。关掉应用再读这里。
    /// 联系人用订单详情设计图上的「示例联系人」。
    /// 第一条地址用订单详情设计图上的「示例地址」，送到家里，并且是默认。
    /// 第二条用预约下单已经在用的「示例酒店，前台代收」，送到酒店。不另编街道门牌。
    static let shippingAddresses: [ShippingAddress] = [
        ShippingAddress(
            id: "address-1",
            contactName: OrderBookingText.designContact,
            isDefault: true,
            addressLine: OrderBookingText.designAddress,
            delivery: .home
        ),
        ShippingAddress(
            id: "address-2",
            contactName: OrderBookingText.designContact,
            isDefault: false,
            addressLine: BookingSample.address,
            delivery: .hotel
        )
    ]

    /// 「我的」上的试妆缩略图已经按造型图验收，不要改成实景，否则这一页会变样。
    /// 绿衣用翠色临风，绛衣用齐胸春罗，双人用窄袖晚风。标注仍按设计图。
    /// 「我的试妆」列表另用 p-basic、p-gather、p-travel，见 savedTryOns。
    /// 走秀那一张是仪式礼服，用套餐和订单里已经在用的凤冠仪成。
    static let mySavedLooks = MySavedLooks(
        tryOns: [
            ProfileThumbnail(id: "tryon-song-elegant", caption: "宋制 · 清雅", imageName: "look-02"),
            ProfileThumbnail(id: "tryon-ming-vintage", caption: "明制 · 复古", imageName: "look-01"),
            ProfileThumbnail(id: "tryon-ming-vivid", caption: "明制 · 明艳", imageName: "look-05")
        ],
        runways: [
            ProfileThumbnail(id: "runway-ceremony", caption: "仪式礼服", imageName: "look-06")
        ]
    )

    /// 「我的试妆」页的三张示例。说明和照片按已确认的设计图。
    /// 宋制 · 清雅是绿衣，用已有 p-basic，竖向裁在 18%。
    /// 明制 · 复古是绛衣，用已有 p-gather，横向 55%、竖向 16%。
    /// 明制 · 明艳是双人合影，用已有 p-travel，竖向裁在 30%。仓库里这张就是合影，不另加一份。
    /// 「我的」上的缩略图仍用造型图。
    static let savedTryOns: [SavedTryOn] = [
        SavedTryOn(
            id: "saved-tryon-song-elegant",
            title: "宋制 · 清雅",
            imageName: "p-basic",
            cropX: 0.50,
            cropY: 0.18
        ),
        SavedTryOn(
            id: "saved-tryon-ming-vintage",
            title: "明制 · 复古",
            imageName: "p-gather",
            cropX: 0.55,
            cropY: 0.16
        ),
        SavedTryOn(
            id: "saved-tryon-ming-vivid",
            title: "明制 · 明艳",
            imageName: "p-travel",
            cropX: 0.50,
            cropY: 0.30
        )
    ]

    /// 「我的走秀」页的一段示例。标题和封面下的小字按已确认的设计图。
    /// 封面是已有的 p-rite，对应设计图里的 real/p_rite.jpg，横向 60%、竖向 30%。
    /// 「我的」上那张缩略图仍用凤冠仪成 look-06，不改成这张实景。
    static let savedRunways: [SavedRunway] = [
        SavedRunway(
            id: "saved-runway-ceremony",
            title: "仪式礼服",
            subtitle: "示例效果",
            imageName: "p-rite",
            cropX: 0.60,
            cropY: 0.30
        )
    ]

    /// 会员中心的示例。浏览不要求登录，和「我的」是同一个人。
    /// 价格文档没给，等级名称也没写，这里都不编。
    /// 有效期按设计图写成一整句，短横线前后有空格，不做日期计算。
    /// 当前方案是月卡。季卡在页面上显示「开通」。
    /// 这份示例不跟着开通或续费改。页面把改动记在 SessionMembership。
    static let membershipCenter = MembershipCenter(
        nickname: guestProfile.nickname,
        validityLabel: "12月1日 \u{2013} 12月31日",
        remainingOutfitChanges: 2,
        benefits: [
            MembershipBenefit(id: "benefit-outfit", title: "多次换装", availability: "有效期内"),
            MembershipBenefit(id: "benefit-styling", title: "多次换妆造", availability: "有效期内")
        ],
        plans: [
            MembershipPlan(
                id: "plan-month",
                name: "月卡",
                summary: "有效期内多次换装、换妆造",
                isCurrent: true
            ),
            MembershipPlan(
                id: "plan-season",
                name: "季卡",
                summary: "有效期内多次换装、换妆造",
                isCurrent: false
            )
        ]
    )

    /// 订单图跟套餐走。套餐换图时，订单不用再写一遍文件名。
    private static func packageImageName(id: String, fallback: String) -> String {
        experiencePackages.first { $0.id == id }?.imageName ?? fallback
    }

    /// 订单详情套餐名下面那一行。和预约下单里套餐的说明是同一句。
    private static func packageDetailLine(id: String) -> String {
        guard let package = experiencePackages.first(where: { $0.id == id }) else { return "" }
        return "\(package.duration) · \(package.includedLine)"
    }

    static func lookList(number: String) -> LookListContent? {
        catalog.first { $0.list.lookNumber == number }?.list
    }

    /// 预约单按造型分组。同一套里如果有的来自套餐，单独成一组，不写成来自造型清单。
    /// 顺序跟造型目录一致，一组里面也按清单原来的顺序。
    static func reservationGroups(
        selectedIDs: Set<String>,
        sources: [String: ReservationItemSource]
    ) -> [ReservationCartGroup] {
        var groups: [ReservationCartGroup] = []
        for entry in catalog {
            let picked = entry.list.items.filter { selectedIDs.contains($0.id) }
            guard !picked.isEmpty else { continue }
            let fromLookList = picked.filter { (sources[$0.id] ?? .lookList) == .lookList }
            let fromPackage = picked.filter { sources[$0.id] == .package }
            if !fromLookList.isEmpty {
                groups.append(group(entry, items: fromLookList, source: .lookList, idSuffix: ""))
            }
            if !fromPackage.isEmpty {
                groups.append(group(entry, items: fromPackage, source: .package, idSuffix: "-package"))
            }
        }
        return groups
    }

    private static func group(
        _ entry: Entry,
        items: [LookListItem],
        source: ReservationItemSource,
        idSuffix: String
    ) -> ReservationCartGroup {
        ReservationCartGroup(
            id: entry.list.lookNumber + idSuffix,
            title: entry.list.name,
            subtitle: "\(entry.list.categoryName) · \(entry.list.lookNumber)",
            sourceLabel: source.label,
            imageName: entry.look.imageName,
            category: entry.look.category,
            items: items
        )
    }

    private struct Entry {
        let look: RunwayLook
        let list: LookListContent
    }

    /// 六套造型。项目数用清单里的实际条数，避免首页写 4 项、清单里却是 6 项。
    /// 「翠色临风」的六项和价格跟造型清单产品说明、设计稿一致，整套是 ¥1,000。
    /// 首页起步价仍是单独的数字，不改成各项相加。
    private static let catalog: [Entry] = [
        make(
            number: "01",
            name: "齐胸春罗",
            category: .tang,
            startingPrice: 720,
            imageName: "look-01",
            items: [
                item("01", 1, "服装", "齐胸襦裙", "尺码 S、M、L", 320, image: "item-01-robe"),
                item("01", 2, "服装", "晕色披帛", "一条", 80, placeholder: "披帛"),
                item("01", 3, "配饰", "金镶玉步摇", "一支", 60, placeholder: "步摇"),
                item("01", 4, "妆造", "唐制明艳妆", "含基础底妆", 140, image: "item-01-face"),
                item("01", 5, "发型", "唐制高髻", "含发簪", 120, image: "item-01-hair")
            ]
        ),
        make(
            number: "02",
            name: "翠色临风",
            category: .ming,
            startingPrice: 680,
            imageName: "look-02",
            items: [
                item("02", 1, "服装", "翠色立领长衫", "尺码 S、M、L", 280, image: "item-02-robe"),
                item("02", 2, "服装", "同色马面裙", "尺码 S、M、L", 180, image: "item-02-skirt"),
                item("02", 3, "配饰", "琥珀流苏禁步", "一串", 40, image: "item-02-bead"),
                item("02", 4, "妆造", "明制清雅妆", "含基础底妆", 120, image: "item-02-face"),
                item("02", 5, "发型", "明制盘发", "含发簪", 80, image: "item-02-hair"),
                item("02", 6, "跟拍", "跟拍 1 小时", "含精修 9 张", 300, placeholder: "跟拍")
            ]
        ),
        make(
            number: "03",
            name: "宋韵清浅",
            category: .song,
            startingPrice: 560,
            imageName: "look-03",
            items: [
                item("03", 1, "服装", "宋制褙子", "尺码 S、M、L", 280, image: "item-03-robe"),
                item("03", 2, "妆造", "宋制清淡妆", "含基础底妆", 160, image: "item-03-face"),
                item("03", 3, "发型", "宋制垂鬟", "含发带", 120, image: "item-03-hair")
            ]
        ),
        make(
            number: "04",
            name: "马面秋声",
            category: .ming,
            startingPrice: 760,
            imageName: "look-04",
            items: [
                item("04", 1, "服装", "秋香立领袄", "尺码 S、M、L", 280, image: "item-04-robe"),
                item("04", 2, "服装", "织金马面裙", "尺码 S、M、L", 240, image: "item-04-skirt"),
                item("04", 3, "配饰", "琥珀流苏禁步", "一串", 40, image: "item-04-bead"),
                item("04", 4, "妆造", "明制暖妆", "含基础底妆", 200, image: "item-04-face")
            ]
        ),
        make(
            number: "05",
            name: "窄袖晚风",
            category: .tang,
            startingPrice: 820,
            imageName: "look-05",
            items: [
                item("05", 1, "服装", "窄袖短襦", "尺码 S、M、L", 260, image: "item-05-robe"),
                item("05", 2, "服装", "间色长裙", "尺码 S、M、L", 220, image: "item-05-skirt"),
                item("05", 3, "配饰", "檀木团扇", "一柄", 60, placeholder: "团扇", unavailable: true),
                item("05", 4, "妆造", "唐制晚妆", "含基础底妆", 180, image: "item-05-face"),
                item("05", 5, "发型", "双环望仙髻", "含发簪", 160, image: "item-05-hair")
            ]
        ),
        make(
            number: "06",
            name: "凤冠仪成",
            category: .ceremony,
            startingPrice: 1680,
            imageName: "look-06",
            items: [
                item("06", 1, "服装", "凤冠霞帔", "尺码 S、M、L", 680, image: "item-06-robe"),
                item("06", 2, "服装", "马面礼服裙", "尺码 S、M、L", 420, image: "item-06-skirt"),
                item("06", 3, "配饰", "点翠凤冠", "一顶", 180, placeholder: "凤冠"),
                item("06", 4, "妆造", "仪式盛妆", "含基础底妆", 220, image: "item-06-face"),
                item("06", 5, "发型", "仪式大髻", "含发饰", 80, image: "item-06-hair"),
                item("06", 6, "跟拍", "全程跟拍", "含精修 18 张", 100, placeholder: "跟拍")
            ]
        )
    ]

    private static func make(
        number: String,
        name: String,
        category: RunwayCategory,
        startingPrice: Int,
        imageName: String,
        items: [LookListItem]
    ) -> Entry {
        let list = LookListContent(
            lookNumber: number,
            name: name,
            categoryName: category.rawValue,
            items: items
        )
        let look = RunwayLook(
            number: number,
            name: name,
            category: category,
            itemCount: items.count,
            startingPrice: startingPrice,
            imageName: imageName
        )
        return Entry(look: look, list: list)
    }

    private static func item(
        _ number: String,
        _ index: Int,
        _ category: String,
        _ name: String,
        _ note: String,
        _ price: Int,
        image: String? = nil,
        placeholder: String? = nil,
        unavailable: Bool = false
    ) -> LookListItem {
        LookListItem(
            id: "\(number)-\(index)",
            category: category,
            name: name,
            note: note,
            price: price,
            isTemporarilyUnavailable: unavailable,
            imageName: image,
            placeholderText: placeholder ?? category
        )
    }

    /// 剧集同款。三部都是虚构示例，按热度从高到低是 A、B、C。
    /// 名称和价格读上面的体验套餐，不另写一份。
    /// 照片：列表 A 用已有 r5。列表 B 和 B 的详情用已有 p-travel，它和设计图的 r7 是同一张。
    /// 仪式礼服用已有 p-rite。c9、日常青色长衫的 p-basic 仓库里原来没有，按设计图补上。
    /// 裁切百分比按设计图：r5 是 50% 18%，r7 偏左是 28% 22%，c9 是 50% 12%，
    /// 仪式礼服偏右是 62% 18%，青色长衫是 50% 18%。
    static let dramas: [DramaSeries] = makeDramas()

    static func dramas(matching nameKeyword: String?) -> [DramaSeries] {
        let sorted = dramas.sorted { $0.heat > $1.heat }
        let keyword = nameKeyword?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !keyword.isEmpty else { return sorted }
        return sorted.filter {
            $0.name.localizedStandardContains(keyword) || L($0.name).localizedStandardContains(keyword)
        }
    }

    static func drama(id: String) -> DramaSeries? {
        dramas.first { $0.id == id }
    }

    private static func makeDramas() -> [DramaSeries] {
        [
            DramaSeries(
                id: "drama-a",
                number: "01",
                name: "示例剧集 A",
                genre: "古装",
                summary: "按角色看风格相似的造型。",
                imageName: "r5",
                imageFocusX: 0.50,
                imageFocusY: 0.18,
                heat: 30,
                looks: compactLooks([
                    roleLook(
                        id: "drama-a-rite",
                        roleName: "女主角",
                        costumeName: "明制红色礼服",
                        packageID: "package-ceremony",
                        imageName: "p-rite",
                        focusX: 0.62,
                        focusY: 0.18,
                        tryOnStyle: .ming
                    ),
                    roleLook(
                        id: "drama-a-daily",
                        roleName: "女主角",
                        costumeName: "日常青色长衫",
                        packageID: "package-travel",
                        imageName: "p-basic",
                        focusX: 0.50,
                        focusY: 0.18,
                        tryOnStyle: nil
                    )
                ])
            ),
            DramaSeries(
                id: "drama-b",
                number: "02",
                name: "示例剧集 B",
                genre: "古装爱情",
                summary: "按角色看风格相似的造型。",
                imageName: "p-travel",
                imageFocusX: 0.28,
                imageFocusY: 0.22,
                heat: 20,
                looks: compactLooks([
                    roleLook(
                        id: "drama-b-tang",
                        roleName: "女主角",
                        costumeName: "粉色唐制襦裙",
                        packageID: "package-basic",
                        imageName: "p-travel",
                        focusX: 0.28,
                        focusY: 0.22,
                        tryOnStyle: .tang
                    )
                ])
            ),
            DramaSeries(
                id: "drama-c",
                number: "03",
                name: "示例剧集 C",
                genre: "古装悬疑",
                summary: "按角色看风格相似的造型。",
                imageName: "c9",
                imageFocusX: 0.50,
                imageFocusY: 0.12,
                heat: 10,
                looks: compactLooks([
                    roleLook(
                        id: "drama-c-song",
                        roleName: "女主角",
                        costumeName: "浅蓝宋制褙子",
                        packageID: "package-gathering",
                        imageName: "c9",
                        focusX: 0.50,
                        focusY: 0.12,
                        tryOnStyle: .song
                    )
                ])
            )
        ]
    }

    private static func compactLooks(_ looks: [DramaRoleLook?]) -> [DramaRoleLook] {
        looks.compactMap { $0 }
    }

    /// 套餐不在已有体验套餐里时，这一行不放进剧里，避免再写一套名称和价格。
    private static func roleLook(
        id: String,
        roleName: String,
        costumeName: String,
        packageID: String,
        imageName: String,
        focusX: Double,
        focusY: Double,
        tryOnStyle: HanfuStyle?
    ) -> DramaRoleLook? {
        guard let package = experiencePackages.first(where: { $0.id == packageID }) else { return nil }
        return DramaRoleLook(
            id: id,
            roleName: roleName,
            costumeName: costumeName,
            similar: DramaSimilarLook(
                id: "\(id)-similar",
                packageID: package.id,
                name: package.name,
                startingPrice: package.startingPrice,
                imageName: imageName,
                imageFocusX: focusX,
                imageFocusY: focusY,
                tryOnStyle: tryOnStyle
            )
        )
    }

    /// 设计图上默认框住的是全套旅拍。从套餐详情进来时不用这个，改用那一套。
    static let tryOnDefaultPackageID = "package-travel"

    static func tryOnOptions() -> TryOnOptions {
        TryOnOptions(
            styles: HanfuStyle.allCases,
            makeups: MakeupLook.allCases,
            hairs: HairStyle.allCases,
            packages: experiencePackages,
            defaultPackageID: tryOnDefaultPackageID
        )
    }

    /// 第一版的示例效果。选了套餐就用那套已有的图，否则按款式用一张首页造型图。
    /// 清制在首页示例里没有单独的照片，先用「窄袖晚风」这一张。
    static func makeTryOnEffect(selection: TryOnSelection) -> TryOnEffect {
        let package = experiencePackages.first { $0.id == selection.packageID }
        let imageName = package?.imageName ?? tryOnSampleImageName(style: selection.style)
        let styleName = selection.style.rawValue
        let makeupName = selection.makeup.rawValue
        let hairName = selection.hair.rawValue
        let title = package?.name ?? "\(styleName) · \(makeupName) · \(hairName)"
        let subtitle = package == nil ? nil : "\(styleName) · \(makeupName) · \(hairName)"
        let clothingName: String
        if let package, let first = package.includedNames.first, first != "服装" {
            clothingName = "\(styleName) · \(first)"
        } else {
            clothingName = "\(styleName)服装"
        }
        let makeupLine: String
        if let package, let includedMakeup = package.includedNames.first(where: { $0.contains("妆") }) {
            makeupLine = "\(makeupName) · \(includedMakeup)"
        } else {
            makeupLine = makeupName
        }
        let followName: String
        if let package, let follow = package.includedNames.first(where: { $0.contains("跟拍") }) {
            followName = follow
        } else {
            followName = "不含跟拍"
        }
        return TryOnEffect(
            id: UUID().uuidString,
            imageName: imageName,
            title: title,
            subtitle: subtitle,
            compareTitle: package?.name ?? styleName,
            compareDetail: makeupName,
            lines: [
                TryOnLookLine(category: "服装", name: clothingName),
                TryOnLookLine(category: "妆造", name: makeupLine),
                TryOnLookLine(category: "发型", name: hairName),
                TryOnLookLine(category: "跟拍", name: followName)
            ],
            selection: selection
        )
    }

    /// 第一版没有走秀视频文件。主角用这次试妆效果已经选好的那张示例图。
    static func makeRunwayVideo(effect: TryOnEffect) -> RunwayVideoSample {
        RunwayVideoSample(
            effect: effect,
            imageName: effect.imageName,
            duration: RunwayVideoSample.sampleDuration,
            isSample: true
        )
    }

    private static func tryOnSampleImageName(style: HanfuStyle) -> String {
        switch style {
        case .tang:
            return "look-01"
        case .song:
            return "look-03"
        case .ming:
            return "look-02"
        case .qing:
            return "look-05"
        }
    }
}
