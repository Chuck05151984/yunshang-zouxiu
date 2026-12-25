import Foundation

/// 第一版示例数据，集中放在这一个文件里。页面不要各自再写一份。
/// 名称和价格都是示例，以后换成服务端数据时删掉这里的内容，接口名称不变。
enum SampleData {
    static let homeRunwayLooks: [RunwayLook] = catalog.map(\.look)

    static func lookList(number: String) -> LookListContent? {
        catalog.first { $0.list.lookNumber == number }?.list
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
}
