import SwiftUI
import GrowthOSCore

struct RootView: View {
    @EnvironmentObject var store: AppStore
    @State private var columnVisibility: NavigationSplitViewVisibility = .all

    var body: some View {
        Group {
            if let error = store.startupError {
                StartupErrorView(message: error)
            } else {
                GeometryReader { geo in
                    NavigationSplitView(columnVisibility: $columnVisibility) {
                        SidebarView()
                            .navigationSplitViewColumnWidth(min: 216, ideal: 224, max: 240)
                    } detail: {
                        DetailRouter()
                            .frame(minWidth: 620, maxWidth: .infinity, maxHeight: .infinity)
                            .background(Theme.canvas)
                            .animation(.easeInOut(duration: 0.18), value: store.route)
                    }
                    .navigationSplitViewStyle(.balanced)
                    .inspector(isPresented: $store.inspectorVisible) {
                        InspectorView()
                            .inspectorColumnWidth(min: 280, ideal: 310, max: 360)
                    }
                    .onAppear {
                        configureWindow()
                        adapt(to: geo.size.width)
                    }
                    .onChange(of: geo.size.width) { _, width in adapt(to: width) }
                }
            }
        }
        .sheet(item: $store.sheet) { sheet in
            GlobalSheetView(sheet: sheet)
                .environmentObject(store)
        }
        .overlay {
            if store.showOnboarding {
                OnboardingView()
                    .environmentObject(store)
                    .transition(.opacity)
            }
        }
        .overlay(alignment: .bottom) {
            if let toast = store.toast {
                Text(toast)
                    .font(Theme.small)
                    .foregroundStyle(Theme.primaryText)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .background(Theme.surface, in: Capsule())
                    .overlay(Capsule().stroke(Theme.separator, lineWidth: 1))
                    .shadow(color: .black.opacity(0.12), radius: 12, y: 4)
                    .padding(.bottom, 22)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.36, dampingFraction: 0.82), value: store.toast)
        .alert("操作未完成", isPresented: Binding(
            get: { store.errorMessage != nil },
            set: { if !$0 { store.errorMessage = nil } }
        )) {
            Button("知道了", role: .cancel) { store.errorMessage = nil }
        } message: {
            Text(store.errorMessage ?? "")
        }
    }

    private func configureWindow() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
            guard let window = NSApp.windows.first(where: { $0.isVisible && $0.canBecomeMain }) else {
                NSLog("[GrowthOS] no main window for sizing")
                return
            }
            window.minSize = NSSize(width: 900, height: 620)
            NSLog("[GrowthOS] window size before: %@", NSStringFromRect(window.frame))
            if window.frame.width < 1100 {
                window.setFrame(NSRect(x: window.frame.origin.x, y: window.frame.origin.y, width: 1280, height: 860), display: true)
                window.center()
            }
            NSLog("[GrowthOS] window size after: %@", NSStringFromRect(window.frame))
        }
    }

    private func adapt(to width: CGFloat) {
        if width < 900, store.inspectorVisible { store.inspectorVisible = false }
        if width < 740, columnVisibility != .detailOnly {
            columnVisibility = .detailOnly
        } else if width >= 740, columnVisibility == .detailOnly {
            columnVisibility = .all
        }
    }
}

struct DetailRouter: View {
    @EnvironmentObject var store: AppStore

    var body: some View {
        Group {
            switch store.route {
            case .today: TodayView()
            case .calendar: CalendarView()
            case .inbox: InboxView()
            case .library: LibraryView()
            case .reflection: ReflectionView()
            case .health: HealthView()
            case .growth: GrowthView()
            case .insights: InsightsView()
            case .settings: SettingsView()
            }
        }
        .id(store.route)
        .transition(.opacity)
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button {
                    store.sheet = .quickCapture
                } label: {
                    Label("快速收集", systemImage: "plus.circle")
                }
                .help("快速收集（⇧⌘K）")

                Button {
                    store.sheet = .search
                } label: {
                    Image(systemName: "magnifyingglass")
                }
                .help("搜索（⌘F）")

                Button {
                    store.inspectorVisible.toggle()
                } label: {
                    Image(systemName: "sidebar.right")
                }
                .help("显示/隐藏 Inspector")
            }
        }
    }
}

struct SidebarView: View {
    @EnvironmentObject var store: AppStore
    @State private var hovered: AppRoute?
    @Namespace private var selectionNamespace

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            brand
            ScrollView {
                VStack(alignment: .leading, spacing: 1) {
                    nav(.today)
                    section("PLAN")
                    nav(.calendar)
                    nav(.inbox)
                    section("LEARN")
                    nav(.library)
                    nav(.reflection)
                    section("LIFE")
                    nav(.health)
                    nav(.growth)
                    nav(.insights)
                    section("")
                    nav(.settings)
                }
                .padding(.horizontal, 10)
                .padding(.bottom, 12)
            }
            Spacer(minLength: 0)
            Button {
                store.sheet = .quickCapture
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "tray.and.arrow.down").font(.system(size: 10))
                    Text("快速收集").font(.system(size: 11))
                    Spacer()
                    Text("⌘⇧K").font(.system(size: 9, design: .monospaced))
                }
                .foregroundStyle(Theme.secondaryText)
                .padding(.horizontal, 18)
                .padding(.vertical, 8)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Button {
                store.revealDataFolder()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "internaldrive").font(.system(size: 10))
                    Text("本地资料库").font(.system(size: 11))
                    Spacer()
                    Image(systemName: "arrow.up.forward.app").font(.system(size: 9))
                }
                .foregroundStyle(Theme.tertiaryText)
                .padding(.horizontal, 18)
                .padding(.vertical, 12)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .background(Theme.canvas)
        .animation(.spring(response: 0.32, dampingFraction: 0.88), value: store.route)
    }

    private var brand: some View {
        HStack(spacing: 11) {
            Image(nsImage: NSApplication.shared.applicationIconImage)
                .resizable()
                .frame(width: 34, height: 34)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Theme.separator.opacity(0.6), lineWidth: 0.5))
            VStack(alignment: .leading, spacing: 1) {
                Text("GrowthOS")
                    .font(.system(size: 15, weight: .medium, design: .serif))
                    .foregroundStyle(Theme.primaryText)
                Text("PERSONAL GROWTH OS")
                    .font(.system(size: 9, weight: .medium))
                    .tracking(1.2)
                    .foregroundStyle(Theme.tertiaryText)
            }
        }
        .padding(.horizontal, 18)
        .padding(.top, 18)
        .padding(.bottom, 22)
    }

    private func section(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 10, weight: .medium))
            .tracking(1.2)
            .foregroundStyle(Theme.tertiaryText)
            .padding(.horizontal, 10)
            .padding(.top, title.isEmpty ? 18 : 18)
            .padding(.bottom, 5)
    }

    private func nav(_ route: AppRoute) -> some View {
        let selected = store.route == route
        return Button {
            store.open(route)
        } label: {
            HStack(spacing: 9) {
                Image(systemName: route.symbol)
                    .font(.system(size: 11.5, weight: .regular))
                    .frame(width: 16)
                    .foregroundStyle(selected ? Theme.accent : Theme.secondaryText)
                Text(route.title)
                    .font(.system(size: 13))
                    .foregroundStyle(selected ? Theme.primaryText : Theme.secondaryText)
                Spacer(minLength: 0)
                if route == .inbox && store.newInboxCount > 0 {
                    Text("\(store.newInboxCount)")
                        .font(.system(size: 9.5, design: .monospaced))
                        .foregroundStyle(Theme.tertiaryText)
                }
            }
            .padding(.vertical, 6)
            .padding(.horizontal, 9)
            .background {
                if selected {
                    RoundedRectangle(cornerRadius: Theme.Radius.small)
                        .fill(Theme.selection)
                        .matchedGeometryEffect(id: "sidebar-selection", in: selectionNamespace)
                } else if hovered == route {
                    RoundedRectangle(cornerRadius: Theme.Radius.small).fill(Theme.selection.opacity(0.5))
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering in hovered = hovering ? route : nil }
    }
}

struct StartupErrorView: View {
    let message: String

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "exclamationmark.octagon")
                .font(.system(size: 30))
                .foregroundStyle(Theme.error)
            Text("无法打开资料库").font(Theme.title)
            Text(message)
                .font(Theme.body)
                .foregroundStyle(Theme.secondaryText)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 460)
            Text("请检查磁盘空间与目录权限。数据不会被覆盖。")
                .font(Theme.small)
                .foregroundStyle(Theme.tertiaryText)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.canvas)
    }
}
