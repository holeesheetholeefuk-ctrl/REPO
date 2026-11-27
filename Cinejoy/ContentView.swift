import SwiftUI

struct ContentView: View {
    @State private var selection = AppConfig.tabs.first!.id

    var body: some View {
        Group {
            if AppConfig.tabs.count > 1 {
                // iOS 26 SDK: TabView automatically gets the floating Liquid Glass tab bar.
                TabView(selection: $selection) {
                    ForEach(AppConfig.tabs) { tab in
                        Tab(tab.title, systemImage: tab.symbol, value: tab.id) {
                            TabHost(tab: tab)
                        }
                    }
                }
                .tint(AppConfig.accent)
            } else {
                TabHost(tab: AppConfig.tabs[0])
            }
        }
        .preferredColorScheme(AppConfig.forceDarkMode ? .dark : nil)
    }
}

struct TabHost: View {
    @StateObject private var model: WebModel

    init(tab: AppConfig.TabItem) {
        _model = StateObject(wrappedValue: WebModel(startURL: tab.url,
                                                    allowedHosts: AppConfig.allowedHosts,
                                                    hideSelectors: AppConfig.hideSelectors))
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            WebContainer(webView: model.webView).ignoresSafeArea()
            if model.failed {
                OfflineView { model.reload() }.transition(.opacity)
            }
        }
        .overlay(alignment: .top) {
            if model.isLoading && model.progress < 1 {
                ProgressView(value: model.progress).progressViewStyle(.linear).tint(AppConfig.accent)
            }
        }
        .overlay(alignment: .topLeading) {
            GlassEffectContainer {
                if model.canGoBack {
                    Button { model.goBack() } label: {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 17, weight: .semibold))
                            .frame(width: 44, height: 44)
                    }
                    .buttonStyle(.plain)
                    .glassEffect(.regular.interactive(), in: .circle)
                    .padding(.leading, 16)
                    .transition(.scale.combined(with: .opacity))
                }
            }
        }
        .animation(.smooth, value: model.canGoBack)
        .animation(.smooth, value: model.failed)
        .sheet(item: $model.externalLink) { SafariView(url: $0.url).ignoresSafeArea() }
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
        .padding()
    }
}
