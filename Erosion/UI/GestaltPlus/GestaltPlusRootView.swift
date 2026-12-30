//
//  GestaltPlusRootView.swift
//  Gestalt+ — iPadはサイドバー＋詳細の2ペイン、小さい画面はタブ
//

import SwiftUI

struct GestaltPlusRootView: View {
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var selection: GestaltPlusDestination? = nil
    @State private var currentTab = 0

    var body: some View {
        if sizeClass == .regular {
            NavigationSplitView {
                List(selection: $selection) {
                    Section {
                        Label("ホーム", systemImage: "house")
                            .tag(GestaltPlusDestination?.none)
                    }
                    ForEach(["システム", "外観", "ファイルと容量", "診断と情報"], id: \.self) { category in
                        Section(category) {
                            ForEach(GestaltPlusDestination.allCases.filter { $0.category == category }) { item in
                                Label(item.title, systemImage: item.symbol)
                                    .tag(Optional(item))
                            }
                        }
                    }
                }
                .navigationTitle("Gestalt+")
            } detail: {
                NavigationStack {
                    if let selection {
                        selection.view
                    } else {
                        GestaltPlusHomeView()
                    }
                }
            }
            .tint(.blue)
        } else {
            TabView(selection: $currentTab) {
                NavigationStack { GestaltPlusHomeView() }
                    .tabItem { Label("ホーム", systemImage: "house") }
                    .tag(0)
                TweaksView()
                    .tabItem { Label("機能", systemImage: "wrench.and.screwdriver") }
                    .tag(1)
                FMRootView()
                    .tabItem { Label("ファイル", systemImage: "folder") }
                    .tag(2)
            }
            .tint(.blue)
        }
    }
}
