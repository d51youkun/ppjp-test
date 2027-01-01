//
//  GestaltPlusRootView.swift
//  Gestalt+ 2.2.0 — タブ分けで全機能を一本管理
//  ホーム／Gestalt／カメラ音無効化／ステータスバー／壁紙・外観／
//  ファイル・ツール／プロファイル・バックアップ／設定・診断（計8タブ）
//

import SwiftUI

struct GestaltPlusRootView: View {
    @State private var currentTab = 0

    var body: some View {
        TabView(selection: $currentTab) {
            NavigationStack { GestaltPlusHomeView() }
                .tabItem { Label("ホーム", systemImage: "house") }
                .tag(0)
            NavigationStack {
                DestinationListView(title: "Gestalt", destinations: [
                    .gestalt, .catalog, .config, .operations, .worseQuery,
                ])
            }
            .tabItem { Label("Gestalt", systemImage: "slider.horizontal.3") }
            .tag(1)
            NavigationStack { CameraShutterMuteView() }
                .tabItem { Label("カメラ音無効化", systemImage: "camera.fill") }
                .tag(7)
            NavigationStack {
                DestinationListView(title: "ステータスバー", destinations: [
                    .statusBar, .lockQuickActions,
                ])
            }
            .tabItem { Label("ステータスバー", systemImage: "antenna.radiowaves.left.and.right") }
            .tag(2)
            NavigationStack {
                DestinationListView(title: "壁紙・外観", destinations: [
                    .posterBoard, .wallpaperCatalog, .liquidGlass,
                    .launchAudio, .ringtones, .keypad,
                ])
            }
            .tabItem { Label("壁紙・外観", systemImage: "photo.on.rectangle.angled") }
            .tag(3)
            NavigationStack {
                DestinationListView(title: "ファイル・ツール", destinations: [
                    .files, .tools, .containerTemplate, .cacheCleaner, .adBlocker,
                ])
            }
            .tabItem { Label("ファイル・ツール", systemImage: "folder") }
            .tag(4)
            NavigationStack {
                List {
                    Section {
                        NavigationLink(destination: TweakProfilesView()) {
                            Label {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Tweakプロファイル")
                                    Text("保存・切替・書き出し・読み込み（マージ適用）")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            } icon: {
                                Image(systemName: "person.crop.rectangle.stack")
                                    .foregroundStyle(.blue)
                            }
                        }
                        NavigationLink(destination: GestaltPlusDestination.appBackup.view) {
                            destinationLabel(.appBackup)
                        }
                        NavigationLink(destination: GestaltPlusDestination.gestalt.view) {
                            Label {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("純正バックアップ・復元")
                                    Text("OriginalGestalt の復元とキャッシュ再構築")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            } icon: {
                                Image(systemName: "arrow.counterclockwise.shield")
                                    .foregroundStyle(.blue)
                            }
                        }
                    } header: {
                        Text("プロファイル・バックアップ")
                    } footer: {
                        Text("プロファイルは保存・切替・書き出し・読み込み（マージ適用）ができます。希望状態・再適用・戻り検出は削除しました。")
                    }
                }
                .navigationTitle("プロファイル・バックアップ")
            }
            .tabItem { Label("プロファイル", systemImage: "person.crop.rectangle.stack") }
            .tag(5)
            NavigationStack {
                DestinationListView(title: "設定・診断", destinations: [
                    .aiDiag, .power, .crash, .appGroup, .voiceMemos, .log, .credits,
                ], showSettings: true)
            }
            .tabItem { Label("設定・診断", systemImage: "gearshape") }
            .tag(6)
        }
        .tint(.blue)
    }

    @ViewBuilder
    private func destinationLabel(_ item: GestaltPlusDestination) -> some View {
        Label {
            VStack(alignment: .leading, spacing: 2) {
                Text(item.title)
                Text(item.subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        } icon: {
            Image(systemName: item.symbol)
                .foregroundStyle(.blue)
        }
    }
}

/// タブ内の機能一覧（既存機能は全部どこかのタブに収める）。
struct DestinationListView: View {
    let title: String
    let destinations: [GestaltPlusDestination]
    var showSettings = false
    @State private var showSettingsSheet = false

    var body: some View {
        List {
            ForEach(destinations) { item in
                NavigationLink(destination: item.view) {
                    Label {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.title)
                            Text(item.subtitle)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    } icon: {
                        Image(systemName: item.symbol)
                            .foregroundStyle(.blue)
                    }
                }
            }
            if showSettings {
                Button {
                    showSettingsSheet = true
                } label: {
                    Label {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("アプリ設定")
                            Text("言語・表示などの設定")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    } icon: {
                        Image(systemName: "gearshape")
                            .foregroundStyle(.blue)
                    }
                }
            }
        }
        .navigationTitle(title)
        .sheet(isPresented: $showSettingsSheet) { SettingsView() }
    }
}
