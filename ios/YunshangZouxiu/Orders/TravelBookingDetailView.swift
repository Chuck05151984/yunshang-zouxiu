import SwiftUI
import UIKit

/// 预约详情。进度、排班、价格尺码和成片相册都按服务端这一笔订单显示。
struct TravelBookingDetailView: View {
    @Environment(\.languageRuntime) private var languageRuntime
    let orderID: String
    var initialOrder: TravelBookingOrder?
    let client: GuestDataAccessing
    let draft: ReservationDraft
    var onBack: () -> Void
    var onGoHome: () -> Void

    @Environment(\.guestSession) private var session
    @State private var order: TravelBookingOrder?
    @State private var loadFailed = false

    var body: some View {
        let _ = languageRuntime.revision
        VStack(spacing: 0) {
            topBar
            content
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Theme.background.ignoresSafeArea())
        .preferredColorScheme(.light)
        .task {
            if order == nil {
                order = initialOrder
            }
            await reload()
        }
        .refreshable {
            await reload()
        }
    }

    private var topBar: some View {
        ZStack {
            Text(L("预约详情"))
                .font(Theme.songti(18))
                .foregroundStyle(Theme.title)
            HStack {
                Button(action: onBack) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 17, weight: .regular))
                        .foregroundStyle(Theme.title)
                        .frame(width: 32, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L("返回"))
                Spacer()
            }
        }
        .padding(.horizontal, Theme.pageInset)
        .frame(height: 44)
    }

    @ViewBuilder
    private var content: some View {
        if let order {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    header(order)
                    progressTimeline(order)
                    scheduleCard(order)
                    priceCard(order)
                    DeliveryAlbumSection(album: order.delivery, phone: session.login?.phoneDigits ?? order.guestPhone)
                }
                .padding(.horizontal, Theme.pageInset)
                .padding(.bottom, 28)
            }
            .scrollIndicators(.hidden)
        } else if loadFailed {
            Text(L("这笔预约暂时没有打开"))
                .font(Theme.pingfang(14))
                .foregroundStyle(Theme.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ProgressView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func header(_ order: TravelBookingOrder) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L(order.displayStatusLabel))
                .font(Theme.songti(28))
                .foregroundStyle(order.status == TravelOrderStatus.canceled.rawValue ? Theme.secondary : Theme.accent)
            Text(Lf("订单号 %@", String(describing: order.orderNo)))
                .font(Theme.pingfang(13))
                .foregroundStyle(Theme.hint)
            HStack(alignment: .center, spacing: 12) {
                ZStack {
                    Theme.placeholder
                    if UIImage(named: order.displayImageName) != nil {
                        Image(order.displayImageName)
                            .resizable()
                            .scaledToFill()
                    }
                }
                .frame(width: 64, height: 80)
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                VStack(alignment: .leading, spacing: 4) {
                    Text(L(order.displayLookName))
                        .font(Theme.pingfang(16))
                        .foregroundStyle(Theme.title)
                    Text("\(order.shootDateLabel) · \(order.displaySessionLabel)")
                        .font(Theme.pingfang(13))
                        .foregroundStyle(Theme.secondary)
                    Text(L(order.scenicSpot))
                        .font(Theme.pingfang(13))
                        .foregroundStyle(Theme.secondary)
                }
            }
            .padding(.top, 6)
        }
        .padding(.top, 8)
    }

    private func progressTimeline(_ order: TravelBookingOrder) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(L("拍摄日进度"))
                .font(Theme.pingfang(16))
                .foregroundStyle(Theme.title)
            if order.status == TravelOrderStatus.canceled.rawValue {
                Text(L("这笔预约已取消"))
                    .font(Theme.pingfang(14))
                    .foregroundStyle(Theme.secondary)
            } else {
                let current = TravelOrderStatus.progressSteps.firstIndex(of: order.resolvedStatus ?? .pending) ?? 0
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(TravelOrderStatus.progressSteps.enumerated()), id: \.element.id) { index, step in
                        HStack(alignment: .top, spacing: 12) {
                            VStack(spacing: 0) {
                                Circle()
                                    .fill(index <= current ? (index == current ? Theme.accent : Theme.title) : Theme.line)
                                    .frame(width: 10, height: 10)
                                if index < TravelOrderStatus.progressSteps.count - 1 {
                                    Rectangle()
                                        .fill(index < current ? Theme.title : Theme.line)
                                        .frame(width: 2, height: 22)
                                }
                            }
                            Text(L(step.label))
                                .font(Theme.pingfang(14))
                                .foregroundStyle(index == current ? Theme.accent : (index < current ? Theme.title : Theme.hint))
                                .padding(.bottom, index < TravelOrderStatus.progressSteps.count - 1 ? 12 : 0)
                        }
                    }
                }
            }
        }
    }

    private func scheduleCard(_ order: TravelBookingOrder) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L("排班与出发"))
                .font(Theme.pingfang(16))
                .foregroundStyle(Theme.title)
            if order.isAwaitingSchedule {
                Text(L("顾问正在安排中"))
                    .font(Theme.pingfang(14))
                    .foregroundStyle(Theme.secondary)
            } else {
                infoRow(L("妆造工作室"), order.studioHubName)
                infoRow(L("工作室地址"), order.studioHubAddress)
                infoRow(L("建议到达时间"), order.meetTime)
                infoRow(L("妆造师"), order.stylistNote.isEmpty ? L("待安排") : order.stylistNote)
                infoRow(L("专车接驳"), order.shuttleNote.isEmpty ? L("待安排") : order.shuttleNote)
                if !order.partnerShopNote.isEmpty {
                    infoRow(L("合作店"), order.partnerShopNote)
                }
                if !order.timeline.isEmpty {
                    ForEach(order.timeline) { step in
                        infoRow(step.name, step.time)
                    }
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.placeholder)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func priceCard(_ order: TravelBookingOrder) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L("价格与尺码"))
                .font(Theme.pingfang(16))
                .foregroundStyle(Theme.title)
            infoRow(L("姓名"), order.guestName)
            infoRow(L("手机号"), order.guestPhone)
            infoRow(L("服务方式"), order.displayServiceLabel)
            if !order.hotelName.isEmpty {
                infoRow(L("酒店"), order.hotelName)
            }
            if !order.hotelRoomNote.isEmpty {
                infoRow(L("房间备注"), order.hotelRoomNote)
            }
            infoRow(L("身高"), Lf("%@ 厘米", String(describing: order.heightCM)))
            infoRow(L("体重"), Lf("%@ 公斤", String(describing: order.weightKG)))
            infoRow(L("服装尺码"), order.clothingSize)
            infoRow(L("基础价"), PriceFormat.yuan(order.basePrice))
            ForEach(order.addOns) { line in
                infoRow(line.name, PriceFormat.yuan(line.price))
            }
            infoRow(L("加项合计"), PriceFormat.yuan(order.addOnsTotal))
            infoRow(L("总价"), PriceFormat.yuan(order.totalPrice))
            if !order.deliverablesSummary.isEmpty {
                Text(L(order.deliverablesSummary))
                    .font(Theme.pingfang(12))
                    .foregroundStyle(Theme.hint)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.placeholder)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func infoRow(_ title: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(L(title))
                .font(Theme.pingfang(14))
                .foregroundStyle(Theme.secondary)
            Spacer(minLength: 8)
            Text(L(value.isEmpty ? "—" : value))
                .font(Theme.pingfang(14))
                .foregroundStyle(Theme.title)
                .multilineTextAlignment(.trailing)
        }
    }

    private func reload() async {
        guard let phone = session.login?.phoneDigits else {
            if order == nil { loadFailed = true }
            return
        }
        do {
            order = try await TravelAPIClient.shared.fetchOrder(id: orderID, phone: phone)
            loadFailed = false
        } catch {
            if order == nil {
                loadFailed = true
            }
        }
    }
}
