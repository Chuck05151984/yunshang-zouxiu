import SwiftUI
import UIKit

/// 我的预约。按当前登录手机号读取横店旅拍预约单。
struct MyTravelBookingsView: View {
    @Environment(\.languageRuntime) private var languageRuntime
    let client: GuestDataAccessing
    let draft: ReservationDraft
    var onBack: () -> Void
    var onGoHome: () -> Void

    @Environment(\.guestSession) private var session
    @State private var orders: [TravelBookingOrder]?
    @State private var loadFailed = false
    @State private var selectedOrder: TravelBookingOrder?
    @State private var pendingLogin: PendingLogin?

    var body: some View {
        let _ = languageRuntime.revision
        VStack(spacing: 0) {
            topBar
            content
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Theme.background.ignoresSafeArea())
        .preferredColorScheme(.light)
        .overlay {
            if let selectedOrder {
                TravelBookingDetailView(
                    orderID: selectedOrder.id,
                    initialOrder: selectedOrder,
                    client: client,
                    draft: draft,
                    onBack: { self.selectedOrder = nil },
                    onGoHome: {
                        self.selectedOrder = nil
                        onGoHome()
                    }
                )
                .transition(.move(edge: .trailing))
            }
        }
        .animation(.easeInOut(duration: 0.22), value: selectedOrder?.id)
        .loginCover(pending: $pendingLogin, client: client)
        .task {
            await load()
        }
        .onChange(of: session.isLoggedIn) { _, loggedIn in
            if loggedIn {
                Task { await load() }
            }
        }
    }

    private var topBar: some View {
        ZStack {
            Text(L("我的预约"))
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
        if !session.isLoggedIn {
            VStack(spacing: 16) {
                Text(L("登录后可以查看自己的横店旅拍预约"))
                    .font(Theme.pingfang(15))
                    .foregroundStyle(Theme.secondary)
                    .multilineTextAlignment(.center)
                Button {
                    pendingLogin = PendingLogin(resume: {
                        Task { await load() }
                    })
                } label: {
                    Text(L("去登录"))
                        .font(Theme.pingfang(15))
                        .foregroundStyle(Color.white)
                        .padding(.horizontal, 22)
                        .frame(height: 44)
                        .background(Capsule().fill(Theme.buttonBlack))
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 32)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let orders {
            if orders.isEmpty {
                Text(L("还没有横店旅拍预约"))
                    .font(Theme.pingfang(14))
                    .foregroundStyle(Theme.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(orders) { order in
                            Button {
                                selectedOrder = order
                            } label: {
                                orderRow(order)
                            }
                            .buttonStyle(.plain)
                            Rectangle()
                                .fill(Theme.line)
                                .frame(height: 1)
                                .padding(.horizontal, Theme.pageInset)
                        }
                    }
                    .padding(.bottom, 16)
                }
                .scrollIndicators(.hidden)
                .refreshable {
                    await load()
                }
            }
        } else if loadFailed {
            VStack(spacing: 12) {
                Text(L("预约暂时没有加载出来"))
                    .font(Theme.pingfang(14))
                    .foregroundStyle(Theme.secondary)
                Button(L("再试一次")) {
                    Task { await load() }
                }
                .font(Theme.pingfang(14))
                .foregroundStyle(Theme.title)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ProgressView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func orderRow(_ order: TravelBookingOrder) -> some View {
        HStack(alignment: .top, spacing: 12) {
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
                HStack {
                    Text(L(order.displayLookName))
                        .font(Theme.pingfang(16))
                        .foregroundStyle(Theme.title)
                        .lineLimit(1)
                    Spacer()
                    Text(L(order.displayStatusLabel))
                        .font(Theme.pingfang(12))
                        .foregroundStyle(Theme.accent)
                }
                Text(order.orderNo)
                    .font(Theme.pingfang(12))
                    .foregroundStyle(Theme.hint)
                Text("\(order.shootDateLabel) · \(order.displaySessionLabel)")
                    .font(Theme.pingfang(13))
                    .foregroundStyle(Theme.secondary)
                Text(L(order.scenicSpot))
                    .font(Theme.pingfang(13))
                    .foregroundStyle(Theme.secondary)
                Text(PriceFormat.yuan(order.totalPrice))
                    .font(Theme.pingfang(15))
                    .foregroundStyle(Theme.title)
            }
        }
        .padding(.horizontal, Theme.pageInset)
        .padding(.vertical, 14)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private func load() async {
        guard session.isLoggedIn, let phone = session.login?.phoneDigits else {
            orders = nil
            loadFailed = false
            return
        }
        do {
            orders = try await TravelAPIClient.shared.fetchMyOrders(phone: phone)
            loadFailed = false
        } catch {
            if orders == nil {
                loadFailed = true
            }
        }
    }
}
