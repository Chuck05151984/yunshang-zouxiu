import Foundation

/// 第一版示例数据，集中放在这一个文件里。页面不要各自再写一份。
/// 名称和价格都是示例，以后换成服务端数据时删掉这里的内容，接口名称不变。
enum SampleData {
    /// 设计稿右上角是「预约单 1」。预约单存在哪里文档没写，这里只给首页数字一个示例。
    static let reservationBadgeCount = 1

    static let homeRunwayLooks: [RunwayLook] = [
        RunwayLook(
            number: "01",
            name: "齐胸春罗",
            category: .tang,
            itemCount: 5,
            startingPrice: 720,
            imageName: "look-01"
        ),
        RunwayLook(
            number: "02",
            name: "翠色临风",
            category: .ming,
            itemCount: 4,
            startingPrice: 680,
            imageName: "look-02"
        ),
        RunwayLook(
            number: "03",
            name: "宋韵清浅",
            category: .song,
            itemCount: 3,
            startingPrice: 560,
            imageName: "look-03"
        ),
        RunwayLook(
            number: "04",
            name: "马面秋声",
            category: .ming,
            itemCount: 4,
            startingPrice: 760,
            imageName: "look-04"
        ),
        RunwayLook(
            number: "05",
            name: "窄袖晚风",
            category: .tang,
            itemCount: 5,
            startingPrice: 820,
            imageName: "look-05"
        ),
        RunwayLook(
            number: "06",
            name: "凤冠仪成",
            category: .ceremony,
            itemCount: 6,
            startingPrice: 1680,
            imageName: "look-06"
        )
    ]
}
