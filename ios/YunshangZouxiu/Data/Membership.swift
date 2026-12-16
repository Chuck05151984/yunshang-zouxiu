import Foundation

/// 会员中心上的一条权益。设计图右侧写的是「有效期内」。
struct MembershipBenefit: Identifiable, Equatable {
    let id: String
    let title: String
    let availability: String
}

/// 一个会员方案。价格文档没给，这里不放价格。
/// 等级名称文档没写，方案上也不放等级。
struct MembershipPlan: Identifiable, Equatable {
    let id: String
    /// 例如月卡、季卡。
    let name: String
    /// 方案名称下面的一句说明。
    let summary: String
    /// 客人现在用的方案。其余方案在设计图上显示「开通」。
    let isCurrent: Bool
}

/// 会员中心这一页要显示的内容。浏览不要求登录。
struct MembershipCenter: Equatable {
    /// 和「我的」是同一个人。
    let nickname: String
    /// 页面上的一整句，例如「12月1日 – 12月31日」。
    /// 示例原样放着。开通和续费之后的句子由 MembershipTerm 拼出来。
    let validityLabel: String
    /// 还可以换装几次。
    let remainingOutfitChanges: Int
    let benefits: [MembershipBenefit]
    let plans: [MembershipPlan]

    /// 当前方案的名称。没有标成当前的方案时是空的，页面不另编一个名字。
    var currentPlanName: String {
        plans.first { $0.isCurrent }?.name ?? ""
    }

    /// 换成这次打开应用里选定的方案和有效期。昵称、权益、剩余换装次数和方案说明不动。
    func withCurrentPlan(_ planName: String, validityLabel: String) -> MembershipCenter {
        MembershipCenter(
            nickname: nickname,
            validityLabel: validityLabel,
            remainingOutfitChanges: remainingOutfitChanges,
            benefits: benefits,
            plans: plans.map { plan in
                MembershipPlan(
                    id: plan.id,
                    name: plan.name,
                    summary: plan.summary,
                    isCurrent: plan.name == planName
                )
            }
        )
    }
}

/// 开通和续费时怎么写有效期。开始日固定是「12月1日」。
/// 月卡开通到 12 月 31 日，季卡开通到次年 2 月 28 日。
/// 续费从现在显示的结束日接着加：月卡一个月，季卡三个月。
/// 二月按 28 日，和设计图里的「2月28日」一致。
enum MembershipTerm {
    /// 和示例有效期同一支短横线，前后各一个空格。
    static let separator = " \u{2013} "
    static let startLabel = "12月1日"

    private struct MonthDay: Equatable {
        var month: Int
        var day: Int

        func addingMonths(_ count: Int) -> MonthDay {
            let shifted = month - 1 + count
            let newMonth = shifted % 12 + 1
            let lastDay = MembershipTerm.days(in: newMonth)
            return MonthDay(month: newMonth, day: min(day, lastDay))
        }
    }

    /// 刚开通这一档时的有效期。不把之前续过的时间带过去。
    static func openedValidity(planName: String) -> String? {
        switch planName {
        case "月卡":
            return period(endingMonth: 12, day: 31)
        case "季卡":
            return period(endingMonth: 2, day: 28)
        default:
            return nil
        }
    }

    /// 在当前这句有效期的结束日上延长。月卡加一个月，季卡加三个月。
    /// 句子读不出来，或方案不是月卡、季卡，就返回 nil，页面不改。
    static func renewedValidity(planName: String, validityLabel: String) -> String? {
        guard let months = renewalMonths(for: planName),
              let end = end(of: validityLabel) else {
            return nil
        }
        let next = end.addingMonths(months)
        return period(endingMonth: next.month, day: next.day)
    }

    private static func renewalMonths(for planName: String) -> Int? {
        switch planName {
        case "月卡":
            return 1
        case "季卡":
            return 3
        default:
            return nil
        }
    }

    private static func period(endingMonth month: Int, day: Int) -> String {
        "\(startLabel)\(separator)\(month)月\(day)日"
    }

    private static func end(of validityLabel: String) -> MonthDay? {
        let parts = validityLabel.components(separatedBy: separator)
        guard parts.count == 2 else { return nil }
        return monthDay(from: parts[1])
    }

    private static func monthDay(from text: String) -> MonthDay? {
        guard text.hasSuffix("日") else { return nil }
        let core = text.dropLast()
        guard let mark = core.firstIndex(of: "月") else { return nil }
        let monthText = core[..<mark]
        let dayText = core[core.index(after: mark)...]
        guard let month = Int(monthText), let day = Int(dayText) else { return nil }
        guard (1...12).contains(month), (1...days(in: month)).contains(day) else { return nil }
        return MonthDay(month: month, day: day)
    }

    /// 四月、六月、九月、十一月是 30 天。二月按设计图写 28 天。其余是 31 天。
    private static func days(in month: Int) -> Int {
        switch month {
        case 1, 3, 5, 7, 8, 10, 12:
            return 31
        case 4, 6, 9, 11:
            return 30
        case 2:
            return 28
        default:
            return 30
        }
    }
}

/// 这次打开应用里，会员中心确认过的方案和有效期。
/// 只留在内存里，不写进手机存储，也不改「获取会员中心」返回的示例。
/// 关掉应用就丢掉。再打开会员中心时，用这里盖住示例。
/// 「我的」不读这里，仍显示示例「月卡」。
final class SessionMembership {
    static let shared = SessionMembership()

    private let lock = NSLock()
    private var planName: String?
    private var validityLabel: String?

    private init() {}

    func applied(to sample: MembershipCenter) -> MembershipCenter {
        lock.lock()
        let name = planName
        let label = validityLabel
        lock.unlock()
        guard let name, let label else { return sample }
        return sample.withCurrentPlan(name, validityLabel: label)
    }

    func remember(planName: String, validityLabel: String, on current: MembershipCenter) -> MembershipCenter {
        lock.lock()
        self.planName = planName
        self.validityLabel = validityLabel
        lock.unlock()
        return current.withCurrentPlan(planName, validityLabel: validityLabel)
    }

    /// 丢掉这次打开应用里确认过的开通或续费。下次打开会员中心仍是示例。
    func clear() {
        lock.lock()
        planName = nil
        validityLabel = nil
        lock.unlock()
    }
}
