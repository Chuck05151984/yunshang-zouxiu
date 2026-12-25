import SwiftUI

/// 页面设计风格规范里的颜色和字体。客人端只用这一套，不另起颜色。
enum Theme {
    static let background = Color.white
    static let title = Color(red: 8 / 255, green: 8 / 255, blue: 8 / 255)
    static let body = Color(red: 26 / 255, green: 26 / 255, blue: 26 / 255)
    static let secondary = Color(red: 67 / 255, green: 67 / 255, blue: 67 / 255)
    static let hint = Color(red: 144 / 255, green: 144 / 255, blue: 144 / 255)
    static let whisper = Color(red: 169 / 255, green: 169 / 255, blue: 166 / 255)
    static let line = Color(red: 229 / 255, green: 229 / 255, blue: 226 / 255)
    static let placeholder = Color(red: 245 / 255, green: 246 / 255, blue: 246 / 255)
    static let buttonBlack = Color(red: 17 / 255, green: 17 / 255, blue: 17 / 255)
    /// 风格规范里的朱红，只少量用在印章、选中下划线和「查看」。
    static let accent = Color(red: 158 / 255, green: 43 / 255, blue: 37 / 255)

    static let pageInset: CGFloat = 20

    static func songti(_ size: CGFloat) -> Font {
        .custom("Songti SC", size: size)
    }

    static func pingfang(_ size: CGFloat) -> Font {
        .custom("PingFang SC", size: size)
    }
}

enum PriceFormat {
    /// 规范要求写成「¥1,680」：人民币符号，千位加逗号。
    static func yuan(_ value: Int) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.groupingSeparator = ","
        formatter.usesGroupingSeparator = true
        let digits = formatter.string(from: NSNumber(value: value)) ?? "\(value)"
        return "¥\(digits)"
    }
}
