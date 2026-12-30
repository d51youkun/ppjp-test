//
//  WallpaperCatalogView.swift
//  Gestalt+ — オンライン壁紙カタログ
//  出典: Terrain（nxtcoreee3）の壁紙カタログ統合を仕様参照（ライセンス不明のためコード流用なし）。
//  API: https://nxtcoreee3.online/wallpapers/api.json（公開JSON、packs配列）
//

import SwiftUI

private struct WallpaperPack: Identifiable {
    let id = UUID()
    let name: String
    let description: String
    let author: String
    let versions: [WallpaperVersion]
}

private struct WallpaperVersion: Identifiable {
    let id = UUID()
    let label: String
    let previewURL: URL?
    let downloadURL: URL?
    let size: Int64
}

struct WallpaperCatalogView: View {
    @State private var packs: [WallpaperPack] = []
    @State private var status = "未取得"
    @State private var loading = false
    @State private var favorites: Set<String> = []
    @State private var downloaded: [String: URL] = [:]

    private let apiURL = URL(string: "https://nxtcoreee3.online/wallpapers/api.json")!

    var body: some View {
        List {
            Section {
                Button(loading ? "取得中…" : "カタログを取得") { fetch() }
                    .disabled(loading)
                Text(status).font(.caption).foregroundStyle(.secondary)
            } footer: {
                Text("Terrain系の公開カタログです。.tendies をダウンロードしたら、ロック画面壁紙画面から適用してください。")
            }
            ForEach(packs) { pack in
                Section {
                    ForEach(pack.versions) { version in
                        VStack(alignment: .leading, spacing: 8) {
                            if let preview = version.previewURL,
                               ["png", "jpg", "jpeg", "gif", "webp"].contains(preview.pathExtension.lowercased()) {
                                AsyncImage(url: preview) { image in
                                    image.resizable().scaledToFit()
                                } placeholder: {
                                    ProgressView().frame(maxWidth: .infinity, minHeight: 120)
                                }
                                .frame(maxHeight: 260)
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                            }
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(version.label.isEmpty ? pack.name : version.label)
                                        .font(.subheadline)
                                    if version.size > 0 {
                                        Text(ByteCountFormatter.string(fromByteCount: version.size, countStyle: .file))
                                            .font(.caption).foregroundStyle(.secondary)
                                    }
                                }
                                Spacer()
                                Button {
                                    toggleFavorite(pack.name)
                                } label: {
                                    Image(systemName: favorites.contains(pack.name) ? "heart.fill" : "heart")
                                        .foregroundStyle(favorites.contains(pack.name) ? .red : .secondary)
                                }
                                if let local = downloaded[pack.name] {
                                    ShareLink(item: local) { Text("共有") }
                                } else if let download = version.downloadURL {
                                    Button("ダウンロード") { downloadPack(pack, from: download) }
                                        .buttonStyle(.borderedProminent)
                                }
                            }
                        }
                        .padding(.vertical, 4)
                    }
                } header: {
                    Text(pack.name)
                } footer: {
                    if !pack.description.isEmpty || !pack.author.isEmpty {
                        Text([pack.description, pack.author.isEmpty ? "" : "by \(pack.author)"]
                            .filter { !$0.isEmpty }.joined(separator: " ・ "))
                    }
                }
            }
        }
        .navigationTitle("オンライン壁紙カタログ")
        .onAppear {
            favorites = Set(UserDefaults.standard.stringArray(forKey: "wallpaperFavorites") ?? [])
            if packs.isEmpty { fetch() }
        }
    }

    private func toggleFavorite(_ name: String) {
        if favorites.contains(name) { favorites.remove(name) } else { favorites.insert(name) }
        UserDefaults.standard.set(Array(favorites), forKey: "wallpaperFavorites")
    }

    private func fetch() {
        loading = true
        status = "取得中…"
        Task {
            do {
                let (data, _) = try await URLSession.shared.data(from: apiURL)
                let parsed = Self.parse(data)
                await MainActor.run {
                    packs = parsed
                    status = parsed.isEmpty ? "カタログを読み取れませんでした" : "\(parsed.count) パック"
                    loading = false
                }
            } catch {
                await MainActor.run {
                    status = "取得失敗: \(error.localizedDescription)"
                    loading = false
                }
            }
        }
    }

    private func downloadPack(_ pack: WallpaperPack, from url: URL) {
        status = "「\(pack.name)」をダウンロード中…"
        Task {
            do {
                let (data, _) = try await URLSession.shared.data(from: url)
                let dir = URL.documentsDirectory.appendingPathComponent("Wallpapers", isDirectory: true)
                try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                let safeName = pack.name.replacingOccurrences(of: "/", with: "-")
                let dest = dir.appendingPathComponent("\(safeName).tendies")
                try data.write(to: dest, options: .atomic)
                await MainActor.run {
                    downloaded[pack.name] = dest
                    status = "「\(pack.name)」を保存しました（\(data.count) バイト）。ロック画面壁紙画面から適用できます。"
                }
            } catch {
                await MainActor.run {
                    status = "ダウンロード失敗: \(error.localizedDescription)"
                }
            }
        }
    }

    private static func parse(_ data: Data) -> [WallpaperPack] {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let rawPacks = object["packs"] as? [[String: Any]] else { return [] }
        return rawPacks.map { raw in
            let versions = (raw["versions"] as? [[String: Any]] ?? []).map { v in
                WallpaperVersion(
                    label: v["label"] as? String ?? "",
                    previewURL: (v["previewURL"] as? String).flatMap(URL.init(string:)),
                    downloadURL: (v["downloadURL"] as? String).flatMap(URL.init(string:)),
                    size: (v["size"] as? NSNumber)?.int64Value ?? 0)
            }
            return WallpaperPack(
                name: raw["name"] as? String ?? "（名前なし）",
                description: raw["description"] as? String ?? "",
                author: raw["author"] as? String ?? "",
                versions: versions)
        }
    }
}
