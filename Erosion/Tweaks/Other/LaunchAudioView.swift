//
//  LaunchAudioView.swift
//  Gestalt+ — 起動画像とアプリ通知音の差し替え
//  出典: GestaltX（GPL-3.0）の App Launch Images / App Audio Library を仕様参照し自前実装。
//  対象アプリのデータコンテナ内キャッシュだけを触り、署名済み .app 本体は変更しない。
//  差し替え前に原本をバックアップし、復元できる。
//

import SwiftUI
import UniformTypeIdentifiers

struct LaunchAudioView: View {
    @State private var bundleID = ""
    @State private var containerPath: String?
    @State private var status = "対象アプリの Bundle ID を入力してください"
    @State private var launchImages: [URL] = []
    @State private var audioFiles: [URL] = []
    @State private var replaceTarget: URL?
    @State private var showImagePicker = false
    @State private var showAudioPicker = false

    var body: some View {
        List {
            Section {
                HStack {
                    TextField("例: com.example.app", text: $bundleID)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Button("検索") { lookup() }
                        .disabled(bundleID.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                Text(status).font(.caption).foregroundStyle(.secondary)
            } footer: {
                Text("起動画像は対象アプリの Library/Caches/Snapshots、通知音は Library/Sounds 等の音声ファイルを対象にします。ペアリング＋LocalDevVPN による通知音パスの自動捕捉は Gestalt+ では未対応で、コンテナ内に見える音声ファイルだけを扱います。")
            }

            if containerPath != nil {
                Section("起動画像 \(launchImages.count) 件") {
                    if launchImages.isEmpty {
                        Text("Snapshots キャッシュが見つかりません（対象アプリを一度起動・終了すると生成されます）")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    ForEach(launchImages, id: \.path) { url in
                        HStack(spacing: 12) {
                            if let image = UIImage(contentsOfFile: url.path) {
                                Image(uiImage: image)
                                    .resizable().scaledToFit()
                                    .frame(width: 44, height: 60)
                                    .clipShape(RoundedRectangle(cornerRadius: 6))
                            }
                            VStack(alignment: .leading, spacing: 2) {
                                Text(url.lastPathComponent).font(.subheadline)
                                Text(url.path).font(.caption2).foregroundStyle(.secondary)
                            }
                            Spacer()
                            ShareLink(item: url) { Image(systemName: "square.and.arrow.up") }
                            Button("差し替え") {
                                replaceTarget = url
                                showImagePicker = true
                            }
                            .buttonStyle(.bordered)
                        }
                    }
                }

                Section("アプリ内音声 \(audioFiles.count) 件") {
                    if audioFiles.isEmpty {
                        Text("コンテナ内に音声ファイルが見つかりません")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    ForEach(audioFiles, id: \.path) { url in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(url.lastPathComponent).font(.subheadline)
                                Text(url.path).font(.caption2).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button("差し替え") {
                                replaceTarget = url
                                showAudioPicker = true
                            }
                            .buttonStyle(.bordered)
                        }
                    }
                }

                Section {
                    Button("バックアップから全て復元", role: .destructive) { restoreAll() }
                } footer: {
                    Text("差し替え前の原本は Documents/LaunchAudioBackups に保管されます。")
                }
            }
        }
        .navigationTitle("起動画像とアプリ音")
        .fileImporter(isPresented: $showImagePicker, allowedContentTypes: [.image]) { result in
            handlePick(result)
        }
        .fileImporter(isPresented: $showAudioPicker, allowedContentTypes: [.audio]) { result in
            handlePick(result)
        }
    }

    private var backupDir: URL {
        let dir = URL.documentsDirectory.appendingPathComponent("LaunchAudioBackups", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private func backupURL(for target: URL) -> URL {
        let key = "\(bundleID)__\(target.lastPathComponent)"
        return backupDir.appendingPathComponent(key)
    }

    private func lookup() {
        let id = bundleID.trimmingCharacters(in: .whitespaces)
        status = "検索中…"
        Task {
            let path = CSStoreEngine.shared.appContainerPath(forBundleID: id)
            guard let path else {
                await MainActor.run {
                    containerPath = nil
                    status = "コンテナが見つかりません（Bundle ID を確認、またはファイルブラウザで一度アプリ一覧を開いてください）"
                }
                return
            }
            _ = await wq.grantAccessAsync(path: path)
            let root = URL(fileURLWithPath: path)
            let snapshots = root.appendingPathComponent("Library/Caches/Snapshots")
            var images: [URL] = []
            if let enumerator = FileManager.default.enumerator(at: snapshots, includingPropertiesForKeys: nil) {
                for case let url as URL in enumerator
                where ["png", "jpg", "jpeg", "ktx"].contains(url.pathExtension.lowercased()) {
                    images.append(url)
                }
            }
            var audios: [URL] = []
            for sub in ["Library/Sounds", "Library/Caches", "Documents"] {
                let dir = root.appendingPathComponent(sub)
                if let enumerator = FileManager.default.enumerator(at: dir, includingPropertiesForKeys: nil) {
                    for case let url as URL in enumerator
                    where ["caf", "aiff", "aif", "wav", "m4a", "mp3"].contains(url.pathExtension.lowercased()) {
                        audios.append(url)
                    }
                }
            }
            await MainActor.run {
                containerPath = path
                launchImages = images.sorted { $0.path < $1.path }
                audioFiles = Array(Set(audios)).sorted { $0.path < $1.path }
                status = "コンテナ: \(path)"
            }
        }
    }

    private func handlePick(_ result: Result<URL, Error>) {
        guard case .success(let picked) = result, let target = replaceTarget else { return }
        let scoped = picked.startAccessingSecurityScopedResource()
        defer { if scoped { picked.stopAccessingSecurityScopedResource() } }
        do {
            let data = try Data(contentsOf: picked)
            let backup = backupURL(for: target)
            if !FileManager.default.fileExists(atPath: backup.path),
               FileManager.default.fileExists(atPath: target.path) {
                try FileManager.default.copyItem(at: target, to: backup)
            }
            let res = writeFileAtomically(data, to: target, createIfMissing: true)
            guard res.0 else { throw res.1 }
            let readback = try Data(contentsOf: target)
            guard readback == data else {
                // ロールバック
                if let original = try? Data(contentsOf: backup) {
                    _ = writeFileAtomically(original, to: target, createIfMissing: true)
                }
                status = "読回検証に失敗したため元に戻しました"
                return
            }
            status = "\(target.lastPathComponent) を差し替えました（原本はバックアップ済み）"
            lookup()
        } catch {
            status = "差し替え失敗: \(error.localizedDescription)"
        }
        replaceTarget = nil
    }

    private func restoreAll() {
        var restored = 0
        for target in launchImages + audioFiles {
            let backup = backupURL(for: target)
            if let data = try? Data(contentsOf: backup),
               writeFileAtomically(data, to: target, createIfMissing: true).0 {
                restored += 1
            }
        }
        status = restored > 0 ? "\(restored) 件を復元しました" : "復元できるバックアップがありません"
        lookup()
    }
}
