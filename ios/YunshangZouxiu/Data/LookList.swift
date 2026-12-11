import Foundation

/// 造型清单里的一项。字段对应数据规范里的造型清单项目。
struct LookListItem: Identifiable, Equatable {
    let id: String
    /// 服装、配饰、妆造、发型、跟拍。
    let category: String
    let name: String
    /// 简短说明，例如尺码或「含精修 9 张」。
    let note: String
    /// 人民币元。
    let price: Int
    /// 为真时按钮显示「暂不可约」，不能加入，整套价格也不算这一项。
    let isTemporarilyUnavailable: Bool
    /// 没有单品图时为空。界面用浅灰底和占位文字。
    let imageName: String?
    let placeholderText: String
}

/// 「获取造型清单」交给页面的一整套。
struct LookListContent: Equatable {
    let lookNumber: String
    let name: String
    /// 明制、唐制、宋制、仪式。造型清单不加清制。
    let categoryName: String
    let items: [LookListItem]

    var itemCount: Int { items.count }

    var summaryLine: String {
        "\(categoryName) · 全套造型 \(itemCount) 项"
    }

    /// 可以加入预约单的项目。暂不可约的不算进整套价格。
    var addableItems: [LookListItem] {
        items.filter { !$0.isTemporarilyUnavailable }
    }

    var wholeSetPrice: Int {
        addableItems.reduce(0) { $0 + $1.price }
    }

    func addedCount(in selected: Set<String>) -> Int {
        items.reduce(0) { count, item in
            selected.contains(item.id) ? count + 1 : count
        }
    }

    func addedTotal(in selected: Set<String>) -> Int {
        items.reduce(0) { total, item in
            selected.contains(item.id) ? total + item.price : total
        }
    }

    func containsAny(in selected: Set<String>) -> Bool {
        items.contains { selected.contains($0.id) }
    }

    /// 所有能加入的项目都已经在预约单里。没有能加入的项目时，不算整套已加入。
    func isWholeSetAdded(in selected: Set<String>) -> Bool {
        let addable = addableItems
        guard !addable.isEmpty else { return false }
        return addable.allSatisfy { selected.contains($0.id) }
    }
}
