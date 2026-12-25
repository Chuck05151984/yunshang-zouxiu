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

/// 收货地址。文档没写具体字段，按列表上已经有的放联系人、是否默认、地址和送到哪里。
/// 「我的」用来数有几个。不接服务端。
/// 这次打开应用里的修改记在 SessionShippingAddresses，不改示例。
struct ShippingAddress: Identifiable, Equatable {
    let id: String
    let contactName: String
    /// 朱红描边的「默认」。列表里始终只有一条；一条都没有时就没有默认。
    let isDefault: Bool
    let addressLine: String
    /// 地址下面的浅灰小字。编辑和新增只给「送到家里」「送到酒店」。
    let delivery: DeliveryMethod

    func withDefault(_ isDefault: Bool) -> ShippingAddress {
        ShippingAddress(
            id: id,
            contactName: contactName,
            isDefault: isDefault,
            addressLine: addressLine,
            delivery: delivery
        )
    }
}

/// 这次打开应用里改过的收货地址。不接服务端。
/// 关掉应用就丢掉，再打开仍是原来的两条示例。
/// nil 表示这次还没改过。空数组表示都删掉了，不要再退回示例。
@Observable
final class SessionShippingAddresses {
    var addresses: [ShippingAddress]?
}

private struct SessionShippingAddressesKey: EnvironmentKey {
    static let defaultValue = SessionShippingAddresses()
}

extension EnvironmentValues {
    var sessionShippingAddresses: SessionShippingAddresses {
        get { self[SessionShippingAddressesKey.self] }
        set { self[SessionShippingAddressesKey.self] = newValue }
    }
}

/// 编辑、新增、删除收货地址的规则。只改这次打开应用里的那一份。
enum ShippingAddressEdits {
    /// 列表里出现过的两种。不到店自取，也不另加别的。
    static let deliveries: [DeliveryMethod] = [.home, .hotel]

    static func normalized(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 不在上面两种里的，编辑页按「送到家里」显示。示例里没有这种情况。
    static func listed(_ delivery: DeliveryMethod) -> DeliveryMethod {
        deliveries.contains(delivery) ? delivery : .home
    }

    /// 联系人或地址空着（前后空格不算）时返回这一句。都填了就返回 nil。
    static func emptyNotice(contact: String, address: String) -> String? {
        let name = normalized(contact)
        let line = normalized(address)
        if name.isEmpty || line.isEmpty {
            return "请填写联系人和地址"
        }
        return nil
    }

    /// 保存一条。editingID 为空就是新增，加在列表最后。
    /// 设为默认时，其余的默认都取消。列表不空时始终只留一条默认。
    /// 把当前默认关掉，而还有别的地址时，剩下的第一条成为默认。
    /// 只剩这一条时，即使关掉，保存后仍是默认。
    static func saved(
        list: [ShippingAddress],
        editingID: String?,
        contactName: String,
        addressLine: String,
        delivery: DeliveryMethod,
        isDefault: Bool
    ) -> [ShippingAddress] {
        guard emptyNotice(contact: contactName, address: addressLine) == nil else { return list }
        let name = normalized(contactName)
        let line = normalized(addressLine)
        let id = editingID ?? "address-\(UUID().uuidString)"
        let entry = ShippingAddress(
            id: id,
            contactName: name,
            isDefault: false,
            addressLine: line,
            delivery: listed(delivery)
        )
        var next = list
        if let editingID {
            guard let index = next.firstIndex(where: { $0.id == editingID }) else { return list }
            next[index] = entry
        } else {
            next.append(entry)
        }
        let wasDefault = list.contains { $0.id == id && $0.isDefault }
        let preferred: String?
        if isDefault || next.count == 1 {
            preferred = id
        } else if wasDefault {
            preferred = next.first { $0.id != id }?.id
        } else {
            preferred = nil
        }
        return singleDefault(next, preferredID: preferred)
    }

    /// 删掉一条。删的是默认，而且还有剩下的，就把剩下的第一条设为默认。
    static func deleted(list: [ShippingAddress], id: String) -> [ShippingAddress] {
        guard let index = list.firstIndex(where: { $0.id == id }) else { return list }
        let wasDefault = list[index].isDefault
        var next = list
        next.remove(at: index)
        let preferred = wasDefault ? next.first?.id : nil
        return singleDefault(next, preferredID: preferred)
    }

    /// preferredID 有值时就用它。没有时留下原来那条默认。一条默认都没有时，用第一条。
    private static func singleDefault(_ list: [ShippingAddress], preferredID: String?) -> [ShippingAddress] {
        guard !list.isEmpty else { return [] }
        let chosen: String
        if let preferredID, list.contains(where: { $0.id == preferredID }) {
            chosen = preferredID
        } else if let existing = list.first(where: \.isDefault) {
            chosen = existing.id
        } else {
            chosen = list[0].id
        }
        return list.map { $0.withDefault($0.id == chosen) }
    }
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
