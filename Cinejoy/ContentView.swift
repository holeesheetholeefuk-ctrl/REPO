import SwiftUI

/// Owns one web view per tab (plus the Search tab) so each keeps its own state.
@MainActor
final class AppStore: ObservableObject {
    private let models: [String: WebModel]
    let searchModel: WebModel

    init() {
        var m: [String: WebModel] = [:]
        for tab in AppConfig.tabs {
            m[tab.id] = WebModel(startURL: tab.url,
                                 allowedHosts: AppConfig.allowedHosts,
                                 hideSelectors: AppConfig.hideSelectors)
        }
        models = m
        searchModel = WebModel(startURL: AppConfig.baseURL,
                               allowedHosts: AppConfig.allowedHosts,
                               hideSelectors: AppConfig.hideSelectors)
    }

    func model(for id: String) -> WebModel { models[id]! }
}

struct ContentView: View {
    private static let searchID = "__search__"

    @StateObject private var store = AppStore()
    @State private var selection = AppConfig.tabs.first!.id
    @State private var query = ""
    @State private var showSettings = false

    var body: some View {
        // iOS 26 SDK: TabView automatically gets the floating Liquid Glass tab bar,
        // and a Tab with role .search becomes the detached glass search button.
        TabView(selection: $selection) {
            ForEach(AppConfig.tabs) { tab in
                Tab(tab.title, systemImage: tab.symbol, value: tab.id) {
                    TabHost(model: store.model(for: tab.id), onSettings: { showSettings = true })
                }
            }

            Tab("Search", systemImage: "magnifyingglass", value: Self.searchID, role: .search) {
                NavigationStack {
                    TabHost(model: store.searchModel, onSettings: { showSettings = true })
                        .navigationTitle("Search")
                        .navigationBarTitleDisplayMode(.inline)
                }
                .searchable(text: $query, prompt: "Movies, shows…")
                .onSubmit(of: .search) { store.searchModel.search(query) }
            }
        }
        .tint(AppConfig.accent)
        .tabBarMinimizeBehavior(.onScrollDown)
        .sensoryFeedback(.selection, trigger: selection)
        .preferredColorScheme(AppConfig.forceDarkMode ? .dark : nil)
        .sheet(isPresented: $showSettings) { SettingsView() }
    }
}

struct TabHost: View {
    @ObservedObject var model: WebModel
    var onSettings: () -> Void = {}

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            WebContainer(webView: model.webView).ignoresSafeArea()
            if model.failed {
                OfflineView { model.reload() }.transition(.opacity)
            }
            if !model.hasLoadedOnce {
                SplashView().transition(.opacity)
            }
        }
        .overlay(alignment: .top) {
            if model.isLoading && model.progress < 1 && !model.playerFullscreen {
                ProgressView(value: model.progress).progressViewStyle(.linear).tint(AppConfig.accent)
            }
        }
        .overlay(alignment: .top) {
            GlassEffectContainer(spacing: 12) {
                HStack {
                    if model.canGoBack {
                        Button { model.goBack() } label: {
                            Image(systemName: "chevron.left")
                                .font(.system(size: 17 * AppConfig.uiScale, weight: .semibold))
                                .frame(width: 44 * AppConfig.uiScale, height: 44 * AppConfig.uiScale)
                        }
                        .buttonStyle(.plain)
                        .glassEffect(.regular.interactive(), in: .circle)
                        .transition(.scale.combined(with: .opacity))
                    }
                    Spacer()
                    if model.canGoBack {
                        if let url = model.currentURL {
                            ShareLink(item: url) {
                                Image(systemName: "square.and.arrow.up")
                                    .font(.system(size: 17 * AppConfig.uiScale, weight: .semibold))
                                    .frame(width: 44 * AppConfig.uiScale, height: 44 * AppConfig.uiScale)
                            }
                            .buttonStyle(.plain)
                            .glassEffect(.regular.interactive(), in: .circle)
                            .transition(.scale.combined(with: .opacity))
                        }
                    } else {
                        Button { onSettings() } label: {
                            Image(systemName: "gearshape.fill")
                                .font(.system(size: 17 * AppConfig.uiScale, weight: .semibold))
                                .frame(width: 44 * AppConfig.uiScale, height: 44 * AppConfig.uiScale)
                        }
                        .buttonStyle(.plain)
                        .glassEffect(.regular.interactive(), in: .circle)
                        .transition(.scale.combined(with: .opacity))
                    }
                }
                .padding(.horizontal, 16 * AppConfig.uiScale)
                .padding(.top, 4)
            }
            .opacity(model.playerFullscreen ? 0 : 1)
            .allowsHitTesting(!model.playerFullscreen)
        }
        .animation(.smooth, value: model.canGoBack)
        .animation(.smooth, value: model.failed)
        .animation(.smooth(duration: 0.4), value: model.hasLoadedOnce)
        .sheet(item: $model.externalLink) { SafariView(url: $0.url).ignoresSafeArea() }
        .onAppear { model.loadIfNeeded() }
        // While the custom player is up, the app chrome gets out of the way.
        .toolbarVisibility(model.playerFullscreen ? .hidden : .automatic, for: .tabBar)
        .toolbarVisibility(model.playerFullscreen ? .hidden : .automatic, for: .navigationBar)
        .statusBarHidden(model.playerFullscreen)
        .persistentSystemOverlays(model.playerFullscreen ? .hidden : .automatic)
    }
}

struct SplashView: View {
    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing: 16) {
                Image(systemName: "play.circle.fill")
                    .font(.system(size: 64))
                    .foregroundStyle(AppConfig.accent)
                    .symbolEffect(.pulse)
                Text(AppConfig.appName)
                    .font(.title.bold())
                    .foregroundStyle(.white)
            }
            .padding(40)
            .glassEffect(.regular, in: .rect(cornerRadius: 40))
            .scaleEffect(AppConfig.uiScale)
        }
    }
}

struct OfflineView: View {
    var retry: () -> Void

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "wifi.slash").font(.system(size: 44, weight: .light))
            Text("Can't connect").font(.title2.bold())
            Text("Check your connection and try again.")
                .font(.subheadline).foregroundStyle(.secondary)
            Button("Try Again", action: retry)
                .buttonStyle(.glassProminent)
                .tint(AppConfig.accent)
        }
        .padding(32)
        .glassEffect(.regular, in: .rect(cornerRadius: 32))
        .scaleEffect(AppConfig.uiScale)
        .padding()
    }
}
