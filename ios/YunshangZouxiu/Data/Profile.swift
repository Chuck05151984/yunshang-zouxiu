import Foundation

/// 「我的」上的示例客人。个人信息具体有哪些项，文档没写全。
/// 这一页只放设计图上能看见的昵称和已经遮住的手机号。
struct GuestProfile: Equatable {
    let nickname: String
    /// 中间四位已经遮住，例如 138****2610。页面上再加「手机号」三个字。
    let maskedPhone: String

    /// 头像圆圈里的字。设计图用昵称的第一个字。
    var avatarCharacter: String {
        String(nickname.prefix(1))
    }
}

/// 收货地址。具体字段文档没写。「我的」只用来数有几个，不打开地址页。
struct ShippingAddress: Identifiable, Equatable {
    let id: String
}

/// 我的试妆、我的走秀在这一页上的一张缩略图。点进去的列表还没设计。
struct ProfileThumbnail: Identifiable, Equatable {
    let id: String
    let caption: String
    let imageName: String
}

/// 获取我的试妆和走秀时一起返回。页面上各画一排缩略图。
struct MySavedLooks: Equatable {
    let tryOns: [ProfileThumbnail]
    let runways: [ProfileThumbnail]
}
