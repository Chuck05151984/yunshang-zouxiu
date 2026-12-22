import SwiftUI
import UIKit

/// 约拍搭子广场。可按拍摄日期、横店景点和黄金光线场次筛选。
/// 线上还没升级时展示三团横店示例，并标明提示，不白屏。
struct BuddyPlazaView: View {
    @Environment(\.languageRuntime) private var languageRuntime
    let client: GuestDataAccessing
    let draft: ReservationDraft
    var onBack: () -> Void
    var presetLookNumber: String? = nil

    @Environment(\.guestSession) private var session
    @State private var groups: [BuddyGroupCard] = []
    @State private var usingFallback = false
    @State private var isLoading = true
    @State private var notice: String?
    @State private var filterDate: Date?
    @State private var filterSpot = "全部"
    @State private var filterSession = "全部"
    @State private var showDatePicker = false
    /// 详情和发起页都用内容本身打开，避免第一次点开是空白页。
    @State private var openedGroup: BuddyGroupDetail?
    @State private var creating: BuddyCreateSeed?
    @State private var pendingLogin: PendingLogin?

    var body: some View {
        let _ = languageRuntime.revision
        VStack(spacing: 0) {
            topBar
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    header
                    filters
                    if usingFallback {
                        Text(L(BuddySampleData.fallbackNotice))
                            .font(Theme.pingfang(13))
                            .foregroundStyle(Theme.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, 12)
                    }
                    if let notice {
                        Text(L(notice))
                            .font(Theme.pingfang(13))
                            .foregroundStyle(Theme.body)
                            .padding(.top, 8)
                    }
                    if isLoading && groups.isEmpty {
                        Text(L("正在读取拼拍团"))
                            .font(Theme.pingfang(14))
                            .foregroundStyle(Theme.hint)
                            .padding(.top, 28)
                    } else if groups.isEmpty {
                        Text(L("这一条件下暂时没有拼拍团"))
                            .font(Theme.pingfang(14))
                            .foregroundStyle(Theme.secondary)
                            .padding(.top, 28)
                    } else {
                        VStack(spacing: 14) {
                            ForEach(groups) { card in
                                Button {
                                    Task { await openGroup(card) }
                                } label: {
                                    BuddyGroupCardRow(card: card)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.top, 16)
                    }
                }
                .padding(.horizontal, Theme.pageInset)
                .padding(.bottom, 24)
            }
            .scrollIndicators(.hidden)
            .refreshable {
                await load()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Theme.background.ignoresSafeArea())
        .preferredColorScheme(.light)
        .sheet(isPresented: $showDatePicker) {
            dateSheet
        }
        .fullScreenCover(item: $openedGroup) { detail in
            BuddyGroupDetailView(
                initial: detail,
                usingFallback: usingFallback,
                client: client,
                draft: draft,
                onBack: { openedGroup = nil },
                onChanged: {
                    Task { await load() }
                }
            )
        }
        .fullScreenCover(item: $creating) { seed in
            BuddyCreateView(
                seed: seed,
                client: client,
                draft: draft,
                onBack: { creating = nil },
                onCreated: { detail in
                    creating = nil
                    openedGroup = detail
                    Task { await load() }
                }
            )
        }
        .loginCover(pending: $pendingLogin, client: client)
        .task {
            await load()
            if let presetLookNumber, creating == nil, openedGroup == nil {
                creating = BuddyCreateSeed(lookNumber: presetLookNumber)
            }
        }
    }

    private var topBar: some View {
        ZStack {
            HStack(spacing: 6) {
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .fill(Theme.accent)
                    .frame(width: 22, height: 22)
                    .overlay {
                        Image(systemName: "cloud.fill")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(Color.white)
                    }
                Text(L("云裳"))
                    .font(Theme.songti(18))
                    .foregroundStyle(Theme.title)
            }
            .accessibilityHidden(true)

            HStack(spacing: 0) {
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
                Button {
                    LoginGate.enter(session: session, pending: $pendingLogin) {
                        creating = BuddyCreateSeed(lookNumber: presetLookNumber ?? "01")
                    }
                } label: {
                    Text(L("发起拼拍"))
                        .font(Theme.pingfang(14))
                        .foregroundStyle(Theme.accent)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, Theme.pageInset)
        .frame(height: 44)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L("横店约拍"))
                .font(Theme.pingfang(13))
                .foregroundStyle(Theme.hint)
            Text(L("约拍搭子"))
                .font(Theme.songti(32))
                .foregroundStyle(Theme.title)
            Text(L("找一位同行的搭子，一起拍黄金光线。"))
                .font(Theme.pingfang(14))
                .foregroundStyle(Theme.secondary)
        }
        .padding(.top, 8)
    }

    private var filters: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(L("拍摄日期"))
                    .font(Theme.pingfang(14))
                    .foregroundStyle(Theme.title)
                Spacer()
                Button {
                    showDatePicker = true
                } label: {
                    Text(L(filterDate.map { TravelDateFormat.display(TravelDateFormat.apiString(from: $0)) } ?? "全部日期"))
                        .font(Theme.pingfang(14))
                        .foregroundStyle(Theme.accent)
                }
                .buttonStyle(.plain)
                if filterDate != nil {
                    Button(L("清除")) {
                        filterDate = nil
                        Task { await load() }
                    }
                    .font(Theme.pingfang(13))
                    .foregroundStyle(Theme.hint)
                }
            }
            chipRow(title: L("横店景点"), items: ["全部"] + HengdianSpot.all, selected: filterSpot) { value in
                filterSpot = value
                Task { await load() }
            }
            chipRow(
                title: L("黄金光线场次"),
                items: ["全部", TravelSession.morning.rawValue, TravelSession.sunset.rawValue],
                selected: filterSession,
                label: { value in
                    if value == "全部" { return "全部" }
                    return TravelSession(rawValue: value)?.label ?? value
                }
            ) { value in
                filterSession = value
                Task { await load() }
            }
        }
        .padding(.top, 18)
    }

    private func chipRow(
        title: String,
        items: [String],
        selected: String,
        label: @escaping (String) -> String = { $0 },
        onSelect: @escaping (String) -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L(title))
                .font(Theme.pingfang(13))
                .foregroundStyle(Theme.hint)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(items, id: \.self) { item in
                        Button {
                            onSelect(item)
                        } label: {
                            Text(L(label(item)))
                                .font(Theme.pingfang(13))
                                .foregroundStyle(selected == item ? Color.white : Theme.title)
                                .padding(.horizontal, 12)
                                .frame(height: 32)
                                .background(Capsule().fill(selected == item ? Theme.buttonBlack : Theme.background))
                                .overlay {
                                    if selected != item {
                                        Capsule().stroke(Theme.secondary.opacity(0.35), lineWidth: 1)
                                    }
                                }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private var dateSheet: some View {
        NavigationStack {
            DatePicker(
                L("拍摄日期"),
                selection: Binding(
                    get: { filterDate ?? Date() },
                    set: { filterDate = $0 }
                ),
                displayedComponents: .date
            )
            .datePickerStyle(.graphical)
            .labelsHidden()
            .tint(Theme.buttonBlack)
            .environment(\.locale, Locale(identifier: "zh_CN"))
            .padding()
            .navigationTitle(L("筛选拍摄日期"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(L("完成")) {
                        showDatePicker = false
                        Task { await load() }
                    }
                    .font(Theme.pingfang(16))
                    .foregroundStyle(Theme.title)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private func load() async {
        isLoading = true
        notice = nil
        let dateText = filterDate.map { TravelDateFormat.apiString(from: $0) }
        let spot = filterSpot == "全部" ? nil : filterSpot
        let sessionValue = filterSession == "全部" ? nil : filterSession
        do {
            let remote = try await TravelAPIClient.shared.fetchBuddyGroups(
                shootDate: dateText,
                scenicSpot: spot,
                session: sessionValue
            )
            groups = remote
            usingFallback = false
        } catch {
            groups = BuddySampleData.filtered(shootDate: dateText, scenicSpot: spot, session: sessionValue)
            usingFallback = true
        }
        isLoading = false
    }

    private func openGroup(_ card: BuddyGroupCard) async {
        if usingFallback, let sample = BuddySampleData.detail(id: card.id) {
            openedGroup = sample
            return
        }
        do {
            openedGroup = try await TravelAPIClient.shared.fetchBuddyGroup(id: card.id)
        } catch {
            if let sample = BuddySampleData.detail(id: card.id) {
                openedGroup = sample
                usingFallback = true
            } else {
                notice = L("暂时打不开这个拼拍团")
            }
        }
    }
}

struct BuddyCreateSeed: Identifiable, Equatable {
    let id = UUID()
    let lookNumber: String
}

private struct BuddyGroupCardRow: View {
    @Environment(\.languageRuntime) private var languageRuntime
    let card: BuddyGroupCard

    var body: some View {
        let _ = languageRuntime.revision
        HStack(alignment: .top, spacing: 12) {
            thumbnail
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(L(card.displayLookName))
                        .font(Theme.pingfang(16))
                        .foregroundStyle(Theme.title)
                        .lineLimit(1)
                    Spacer()
                    Text(L(card.status))
                        .font(Theme.pingfang(11))
                        .foregroundStyle(Color.white)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(card.isRecruiting ? Theme.accent : Theme.secondary))
                }
                Text("\(card.shootDateLabel) · \(card.displaySessionLabel)")
                    .font(Theme.pingfang(12))
                    .foregroundStyle(Theme.secondary)
                Text(L(card.scenicSpot))
                    .font(Theme.pingfang(12))
                    .foregroundStyle(Theme.secondary)
                HStack(spacing: 8) {
                    Text(L(card.remainLabel))
                        .font(Theme.pingfang(12))
                        .foregroundStyle(Theme.accent)
                    Text(Lf("%@/%@ 人", String(describing: card.currentSize), String(describing: card.targetSize)))
                        .font(Theme.pingfang(12))
                        .foregroundStyle(Theme.hint)
                }
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(PriceFormat.yuan(card.buddyPrice))
                        .font(Theme.pingfang(16))
                        .foregroundStyle(Theme.title)
                    Text(Lf("立省 %@", String(describing: PriceFormat.yuan(card.savings))))
                        .font(Theme.pingfang(12))
                        .foregroundStyle(Theme.accent)
                }
                if !card.requirementTags.isEmpty {
                    Text(L(card.requirementTags.joined(separator: " · ")))
                        .font(Theme.pingfang(12))
                        .foregroundStyle(Theme.hint)
                        .lineLimit(2)
                }
            }
        }
        .padding(12)
        .background(Theme.placeholder)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private var thumbnail: some View {
        ZStack {
            Theme.background
            if UIImage(named: card.displayImageName) != nil {
                Image(card.displayImageName)
                    .resizable()
                    .scaledToFill()
            }
        }
        .frame(width: 72, height: 96)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .accessibilityHidden(true)
    }
}
