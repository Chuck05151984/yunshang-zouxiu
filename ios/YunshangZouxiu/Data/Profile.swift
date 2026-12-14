import Foundation
import Observation
import SwiftUI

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

/// 这次打开应用里保存过的昵称。不接服务端。
/// 关掉应用就丢掉，再打开仍是示例「林晚」。
/// 只给「我的」和编辑资料用。预约下单、会员中心仍读原来的示例，不跟着改。
@Observable
final class SessionNickname {
    var nickname: String?
}

private struct SessionNicknameKey: EnvironmentKey {
    static let defaultValue = SessionNickname()
}

extension EnvironmentValues {
    var sessionNickname: SessionNickname {
        get { self[SessionNicknameKey.self] }
        set { self[SessionNicknameKey.self] = newValue }
    }
}

/// 收货地址。文档没写具体字段，这一页按设计图放联系人、是否默认、地址和送到哪里。
/// 「我的」只用来数有几个。不接服务端。
struct ShippingAddress: Identifiable, Equatable {
    let id: String
    let contactName: String
    /// 设计图上朱红描边的「默认」。示例里只有第一条是默认。
    let isDefault: Bool
    let addressLine: String
    /// 地址下面的浅灰小字。用已有的配送方式，页面上就是「送到家里」「送到酒店」。
    let delivery: DeliveryMethod
}

/// 「我的」上的试妆、走秀缩略图。试妆列表在「我的试妆」里，用另一组实景，不改这里的图。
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

/// 「我的试妆」里的一张已保存效果。第一版是设计图上的三张示例。
/// 裁切按设计图的 object-position：横向、纵向都是 0 到 1。
struct SavedTryOn: Identifiable, Equatable {
    let id: String
    let title: String
    let imageName: String
    let cropX: Double
    let cropY: Double
}

/// 「我的走秀」里保存过的一段。第一版是设计图上的一段示例。
/// 裁切按设计图的 object-position：横向、纵向都是 0 到 1。
/// 字段都不写初始值。带初始值的 let 不会进入合成的逐项初始化，调用处就传不进去。
struct SavedRunway: Identifiable, Equatable {
    let id: String
    let title: String
    /// 封面下面的小灰字。设计图是「示例效果」。
    let subtitle: String
    let imageName: String
    let cropX: Double
    let cropY: Double
}
