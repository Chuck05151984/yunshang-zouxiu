import SwiftUI
import UIKit

/// 造型清单。首页把当前定格的那一套交过来，这里按那一套显示，不是固定「翠色临风」。
/// 点「×」、向下滑动，或点外面，由系统弹层关掉。关掉后首页从这一套继续播放。
/// 「预约这套」先按产品说明整套加入（还没有这套的项目时），再打开预约下单。返回回到这一份清单。
/// 设计稿上没有体验套餐入口，这一版不放。
struct LookListSheet: View {
    @Environment(\.languageRuntime) private var languageRuntime
    let look: RunwayLook
    let client: GuestDataAccessing
    let draft: ReservationDraft
    var onOpenPackages: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var content: LookListContent?
    @State private var travelCard: TravelLookCard?
    @State private var loadFailed = false
    /// 预约页只由这一份内容打开。再配一个布尔开关时，第一次点「预约这套」会先打开空白页。
    @State private var presentedBooking: PresentedBooking?
    @State private var presentedBuddyCreate: BuddyCreateSeed?
    @State private var closeLookListAfterBooking = false

    var body: some View {
        let _ = languageRuntime.revision
        VStack(spacing: 0) {
            header
            Rectangle()
                .fill(Theme.line)
                .frame(height: 1)
                .padding(.horizontal, Theme.pageInset)

            if let content {
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(content.items) { item in
                            itemRow(item)
                            Rectangle()
                                .fill(Theme.line)
                                .frame(height: 1)
                                .padding(.horizontal, Theme.pageInset)
                        }
                    }
                    .padding(.bottom, 8)
                }
                .scrollIndicators(.hidden)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                footer(content)
            } else if loadFailed {
                Text(L("这套造型暂时没有清单"))
                    .font(Theme.pingfang(14))
                    .foregroundStyle(Theme.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(.horizontal, 24)
            } else {
                Spacer()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Theme.background)
        .preferredColorScheme(.light)
        .task(id: look.number) {
            await load()
        }
        .presentationDetents([.fraction(0.86)])
        .presentationDragIndicator(.visible)
        .presentationBackground(Theme.background)
        .presentationCornerRadius(22)
        .fullScreenCover(item: $presentedBooking, onDismiss: {
            guard closeLookListAfterBooking else { return }
            closeLookListAfterBooking = false
            Task { @MainActor in
                dismiss()
            }
        }) { presented in
            BookingOrderView(
                subject: presented.subject,
                client: client,
                draft: draft,
                onBack: { presentedBooking = nil },
                onGoHome: {
                    closeLookListAfterBooking = true
                    presentedBooking = nil
                },
                onOpenPackages: {
                    presentedBooking = nil
                    onOpenPackages()
                }
            )
        }
        .fullScreenCover(item: $presentedBuddyCreate) { seed in
            BuddyCreateView(
                seed: seed,
                client: client,
                draft: draft,
                onBack: { presentedBuddyCreate = nil },
                onCreated: { _ in
                    presentedBuddyCreate = nil
                }
            )
        }
    }

    private var displayName: String {
        content?.name ?? look.name
    }

    private var summaryLine: String {
        content?.summaryLine ?? Lf("%@ · 全套造型 %@ 项", String(describing: look.category.rawValue), String(describing: look.itemCount))
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 12) {
                Text(L("本套造型"))
                    .font(Theme.pingfang(12))
                    .foregroundStyle(Theme.hint)
                Spacer(minLength: 0)
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 12, weight: .light))
                        .foregroundStyle(Theme.body)
                        .frame(width: 32, height: 32)
                        .overlay {
                            Circle().stroke(Theme.line, lineWidth: 1)
                        }
                        .padding(6)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L("关闭"))
            }
            Text(L(displayName))
                .font(Theme.songti(28))
                .foregroundStyle(Theme.title)
                .padding(.top, 14)
            Text(L(summaryLine))
                .font(Theme.pingfang(13))
                .foregroundStyle(Theme.secondary)
                .padding(.top, 6)
            if let travelCard {
                travelInfo(travelCard)
                    .padding(.top, 8)
            } else if look.hasTravelInfo {
                travelInfoFromLook
                    .padding(.top, 8)
            }
        }
        .padding(.horizontal, Theme.pageInset)
        .padding(.top, 8)
        .padding(.bottom, 14)
    }

    private func itemRow(_ item: LookListItem) -> some View {
        let added = draft.contains(item.id)
        return HStack(alignment: .center, spacing: 12) {
            ItemThumbnail(item: item)
            VStack(alignment: .leading, spacing: 2) {
                Text(L(item.category))
                    .font(Theme.pingfang(11))
                    .foregroundStyle(Theme.hint)
                Text(L(item.name))
                    .font(Theme.pingfang(15))
                    .foregroundStyle(Theme.title)
                    .lineLimit(1)
                Text(L(item.note))
                    .font(Theme.pingfang(12))
                    .foregroundStyle(Theme.secondary)
                    .lineLimit(1)
                Text(PriceFormat.yuan(item.price))
                    .font(Theme.pingfang(14))
                    .foregroundStyle(Theme.body)
                    .padding(.top, 2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            addControl(item, added: added)
        }
        .padding(.horizontal, Theme.pageInset)
        .padding(.vertical, 12)
    }

    @ViewBuilder
    private func addControl(_ item: LookListItem, added: Bool) -> some View {
        if item.isTemporarilyUnavailable {
            LookListPill(title: L("暂不可约"), filled: false, dimmed: true)
                .accessibilityLabel(Lf("暂不可约，%@", String(describing: item.name)))
        } else if added {
            Button {
                draft.toggle(item)
            } label: {
                LookListPill(title: L("已加入"), filled: true, dimmed: false)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Lf("已加入，%@", String(describing: item.name)))
            .accessibilityHint(L("轻点取消"))
        } else {
            Button {
                draft.toggle(item)
            } label: {
                LookListPill(title: L("＋ 加入"), filled: false, dimmed: false)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Lf("加入，%@", String(describing: item.name)))
        }
    }

    private func footer(_ content: LookListContent) -> some View {
        let selected = draft.addedIDs
        let addedCount = content.addedCount(in: selected)
        let addedTotal = content.addedTotal(in: selected)
        let wholeSetAdded = content.isWholeSetAdded(in: selected)
        let wholeTitle = wholeSetAdded
            ? L("已整套加入")
            : Lf("整套加入 · %@", String(describing: PriceFormat.yuan(content.wholeSetPrice)))

        return VStack(spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text(Lf("已加入 %@ 项", String(describing: addedCount)))
                    .font(Theme.pingfang(14))
                    .foregroundStyle(Theme.body)
                Spacer(minLength: 8)
                HStack(spacing: 4) {
                    Text(L("合计"))
                        .font(Theme.pingfang(14))
                        .foregroundStyle(Theme.secondary)
                    Text(PriceFormat.yuan(addedTotal))
                        .font(Theme.pingfang(15))
                        .foregroundStyle(Theme.title)
                }
            }
            .accessibilityElement(children: .combine)

            footerButtons(content, wholeTitle: wholeTitle)
            Button {
                presentedBuddyCreate = BuddyCreateSeed(lookNumber: look.number)
            } label: {
                Text(L("发起拼拍"))
                    .font(Theme.pingfang(14))
                    .foregroundStyle(Theme.accent)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.plain)
            .accessibilityHint(L("用这套造型发起横店拼拍"))
        }
        .padding(.horizontal, Theme.pageInset)
        .padding(.top, 14)
        .padding(.bottom, 8)
        .background(Theme.background)
    }

    /// 黑按钮宽一些，旁边是描边的「预约这套」，和设计稿一样并排。
    private func footerButtons(_ content: LookListContent, wholeTitle: String) -> some View {
        GeometryReader { proxy in
            let gap: CGFloat = 12
            let bookWidth = min(148, max(120, proxy.size.width * 0.38))
            let wholeWidth = max(0, proxy.size.width - gap - bookWidth)
            HStack(spacing: gap) {
                Button {
                    draft.addWholeSet(content)
                } label: {
                    Text(L(wholeTitle))
                        .font(Theme.pingfang(15))
                        .foregroundStyle(Color.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .frame(width: wholeWidth, height: 48)
                        .background(Theme.buttonBlack)
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L(wholeTitle))

                Button {
                    draft.addWholeSetIfLookAbsent(content)
                    presentedBooking = PresentedBooking(subject: .look(look, content: content))
                } label: {
                    Text(L("预约这套"))
                        .font(Theme.pingfang(15))
                        .foregroundStyle(Theme.title)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .frame(width: bookWidth, height: 48)
                        .background(Theme.background)
                        .clipShape(Capsule())
                        .overlay {
                            Capsule().stroke(Theme.buttonBlack, lineWidth: 1)
                        }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L("预约这套"))
                .accessibilityHint(L("打开预约下单"))
            }
        }
        .frame(height: 48)
    }

    private func load() async {
        travelCard = TravelLookCatalog.shared.cached(number: look.number)
        if travelCard == nil {
            travelCard = await TravelLookCatalog.shared.look(number: look.number)
        }
        do {
            content = try await client.fetchLookList(for: look)
            loadFailed = false
        } catch {
            content = nil
            loadFailed = true
        }
    }

    private func travelInfo(_ card: TravelLookCard) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            if card.durationMinutes > 0 {
                Text(Lf("预计妆造 %@ 分钟", String(describing: card.durationMinutes)))
            }
            if !card.recommendedSpots.isEmpty {
                Text(Lf("横店推荐 %@", String(describing: card.recommendedSpots.joined(separator: "、"))))
            }
            if card.soloPrice > 0 {
                let buddy = card.buddyPrice > 0 ? Lf(" · 拼拍参考 %@", String(describing: PriceFormat.yuan(card.buddyPrice))) : ""
                Text(Lf("单人参考 %@%@", String(describing: PriceFormat.yuan(card.soloPrice)), String(describing: buddy)))
            }
        }
        .font(Theme.pingfang(12))
        .foregroundStyle(Theme.secondary)
    }

    private var travelInfoFromLook: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let minutes = look.durationMinutes {
                Text(Lf("预计妆造 %@ 分钟", String(describing: minutes)))
            }
            if !look.recommendedSpots.isEmpty {
                Text(Lf("横店推荐 %@", String(describing: look.recommendedSpots.joined(separator: "、"))))
            }
            if let solo = look.soloPrice {
                let buddy = look.buddyPrice.map { Lf(" · 拼拍参考 %@", String(describing: PriceFormat.yuan($0))) } ?? ""
                Text(Lf("单人参考 %@%@", String(describing: PriceFormat.yuan(solo)), String(describing: buddy)))
            }
        }
        .font(Theme.pingfang(12))
        .foregroundStyle(Theme.secondary)
    }
}

/// 一次「预约这套」。用新的标识打开全屏页，避免和上一次预约当成同一页。
private struct PresentedBooking: Identifiable {
    let id = UUID()
    let subject: BookingSubject
}

private struct ItemThumbnail: View {
    @Environment(\.languageRuntime) private var languageRuntime
    let item: LookListItem

    var body: some View {
        let _ = languageRuntime.revision
        ZStack {
            Theme.placeholder
            if let imageName = item.imageName, UIImage(named: imageName) != nil {
                Image(imageName)
                    .resizable()
                    .scaledToFill()
            } else {
                Text(L(item.placeholderText))
                    .font(Theme.pingfang(11))
                    .foregroundStyle(Theme.hint)
            }
        }
        .frame(width: 56, height: 56)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .accessibilityHidden(true)
    }
}

private struct LookListPill: View {
    @Environment(\.languageRuntime) private var languageRuntime
    let title: String
    let filled: Bool
    let dimmed: Bool

    var body: some View {
        let _ = languageRuntime.revision
        Text(L(title))
            .font(Theme.pingfang(13))
            .foregroundStyle(filled ? Color.white : (dimmed ? Theme.hint : Theme.body))
            .lineLimit(1)
            .padding(.horizontal, 12)
            .frame(minWidth: 88, minHeight: 34)
            .background(filled ? Theme.buttonBlack : Theme.background)
            .clipShape(Capsule())
            .overlay {
                if !filled {
                    Capsule().stroke(Theme.line, lineWidth: 1)
                }
            }
    }
}

#Preview {
    LookListSheet(
        look: SampleData.homeRunwayLooks[1],
        client: SampleGuestDataAccess(),
        draft: ReservationDraft(),
        onOpenPackages: {}
    )
}
