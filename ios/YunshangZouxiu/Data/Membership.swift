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
    /// 设计图上的一整句，例如「12月1日 – 12月31日」。不做日期计算。
    let validityLabel: String
    /// 还可以换装几次。
    let remainingOutfitChanges: Int
    let benefits: [MembershipBenefit]
    let plans: [MembershipPlan]

    /// 当前方案的名称。没有标成当前的方案时是空的，页面不另编一个名字。
    var currentPlanName: String {
        plans.first { $0.isCurrent }?.name ?? ""
    }
}
