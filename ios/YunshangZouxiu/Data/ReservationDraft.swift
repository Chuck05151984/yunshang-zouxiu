import Foundation
import Observation

/// 客人这次打开应用时已经加入的项目。
/// 预约单保存在手机上还是服务端，文档没写，所以这里只记在内存里，关掉应用就没有了。
/// 没有做预约单页面。首页右上角的数字用这里的数量。
@MainActor
@Observable
final class ReservationDraft {
    private(set) var addedIDs: Set<String> = []

    var count: Int { addedIDs.count }

    func contains(_ id: String) -> Bool {
        addedIDs.contains(id)
    }

    /// 再点一次「已加入」就取消。暂不可约的项目加不进去。
    func toggle(_ item: LookListItem) {
        guard !item.isTemporarilyUnavailable else { return }
        var next = addedIDs
        if next.contains(item.id) {
            next.remove(item.id)
        } else {
            next.insert(item.id)
        }
        addedIDs = next
    }

    /// 已经加入的不重复计算。暂不可约的不加。
    func addWholeSet(_ content: LookListContent) {
        var next = addedIDs
        for item in content.addableItems {
            next.insert(item.id)
        }
        addedIDs = next
    }

    /// 「预约这套」：预约单里还没有这套的项目时，先整套加入。
    /// 预约下单页还没做，调用这里的页面不要再打开新页面。
    func addWholeSetIfLookAbsent(_ content: LookListContent) {
        guard !content.containsAny(in: addedIDs) else { return }
        addWholeSet(content)
    }
}
