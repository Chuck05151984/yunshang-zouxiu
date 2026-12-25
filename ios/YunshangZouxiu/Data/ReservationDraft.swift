import Foundation
import Observation

/// 这一项是从造型清单加入的，还是从套餐加入的。
/// 预约单分组右边按这个显示，不把套餐写成来自造型清单。
enum ReservationItemSource: Equatable {
    case lookList
    case package

    var label: String {
        switch self {
        case .lookList:
            return "来自造型清单"
        case .package:
            return "来自套餐"
        }
    }
}

/// 预约单里同一套造型、同一个来源的一组。
struct ReservationCartGroup: Identifiable, Equatable {
    let id: String
    let title: String
    /// 例如「明制 · 02」。
    let subtitle: String
    let sourceLabel: String
    /// 预约下单页只能放一张图，用这一套造型的图。
    let imageName: String
    let category: RunwayCategory
    let items: [LookListItem]

    var itemTotal: Int {
        items.reduce(0) { $0 + $1.price }
    }
}

/// 客人这次打开应用时已经加入的项目。
/// 预约单保存在手机上还是服务端，文档没写，所以这里只记在内存里，关掉应用就没有了。
/// 右上角的数字和预约单页都用这里的数量。刚打开时是空的，不预放设计图里的三件。
@MainActor
@Observable
final class ReservationDraft {
    private(set) var addedIDs: Set<String> = []
    /// 和 addedIDs 一起变。缺了就当成造型清单，避免把旧数据标错。
    private(set) var sources: [String: ReservationItemSource] = [:]

    var count: Int { addedIDs.count }

    func contains(_ id: String) -> Bool {
        addedIDs.contains(id)
    }

    func source(for id: String) -> ReservationItemSource {
        sources[id] ?? .lookList
    }

    /// 再点一次「已加入」就取消。暂不可约的项目加不进去。
    /// 从造型清单点进来的，来源记成造型清单。
    func toggle(_ item: LookListItem) {
        guard !item.isTemporarilyUnavailable else { return }
        var next = addedIDs
        var nextSources = sources
        if next.contains(item.id) {
            next.remove(item.id)
            nextSources.removeValue(forKey: item.id)
        } else {
            next.insert(item.id)
            nextSources[item.id] = .lookList
        }
        sources = nextSources
        addedIDs = next
    }

    /// 注销账号时丢掉还没提交的项目。右上角数字回到 0。
    func clear() {
        addedIDs = []
        sources = [:]
    }

    /// 预约单里点「删除」。造型清单上这一项会回到「＋ 加入」。
    func remove(_ id: String) {
        guard addedIDs.contains(id) else { return }
        var next = addedIDs
        next.remove(id)
        var nextSources = sources
        nextSources.removeValue(forKey: id)
        sources = nextSources
        addedIDs = next
    }

    /// 已经加入的不重复计算。暂不可约的不加。来源记成造型清单。
    func addWholeSet(_ content: LookListContent) {
        var next = addedIDs
        var nextSources = sources
        for item in content.addableItems {
            next.insert(item.id)
            nextSources[item.id] = .lookList
        }
        sources = nextSources
        addedIDs = next
    }

    /// 「预约这套」：预约单里还没有这套的项目时，先整套加入。
    /// 造型清单在加入之后再打开预约下单。
    func addWholeSetIfLookAbsent(_ content: LookListContent) {
        guard !content.containsAny(in: addedIDs) else { return }
        addWholeSet(content)
    }
}
