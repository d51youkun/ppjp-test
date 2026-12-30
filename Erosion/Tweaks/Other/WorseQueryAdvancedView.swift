//
//  WorseQueryAdvancedView.swift
//  Erosion
//
//  1.2.0: worse_query / hotd0g の生ツール。
//  任意パスの認可取得・保持・解放、保持中ハンドル一覧、
//  フォルダ一覧表示、共有、ファイルブラウザへの導線。
//
//  安全策:
//  - 危険パス（OperationsView の遮断対象相当）は書き込み認可の取得を
//    遮断し、理由を表示する。読み取り認可と一覧表示は許可する。
//  - 解放は明示操作のみ。保持中の認可を勝手に手放さない。
//

import SwiftUI

struct WorseQueryAdvancedView: View {
    @State private var pathText = "/private/var/mobile/Containers/Data/Application"
    @State private var requireWrite = false
    @State private var isGranting = false
    @State private var lastResult: String?
    @State private var lastSucceeded = false
    @State private var heldHandles: [HeldHandle] = []

    private struct HeldHandle: Identifiable {
        var id: String { path }
        let path: String
        let handle: Int64
    }
    @State private var listing: [ListingEntry] = []
    @State private var listingNote: String?

    private struct ListingEntry: Identifiable {
        let id: String
        let name: String
        let isDirectory: Bool
        let size: Int64
    }

    private var trimmedPath: String {
        pathText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var blockedReason: String? {
        guard !trimmedPath.isEmpty else { return nil }
        return Self.blockedSystemPathReason(for: URL(fileURLWithPath: trimmedPath))
    }

    var body: some View {
        List {
            Section {
                TextField("パスを入力", text: $pathText, axis: .vertical)
                    .font(.system(.caption, design: .monospaced))
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .lineLimit(1...3)
                Toggle("書き込み認可も取得する", isOn: $requireWrite)
                if requireWrite, let blockedReason {
                    Label(blockedReason, systemImage: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
                Button {
                    grant()
                } label: {
                    HStack {
                        Label("認可を取得して保持", systemImage: "key.fill")
                        if isGranting {
                            Spacer()
                            ProgressView()
                        }
                    }
                }
                .disabled(isGranting || trimmedPath.isEmpty || (requireWrite && blockedReason != nil))
                if let lastResult {
                    Label(lastResult,
                          systemImage: lastSucceeded ? "checkmark.circle.fill" : "xmark.circle.fill")
                        .font(.caption)
                        .foregroundStyle(lastSucceeded ? Color.green : Color.red)
                        .textSelection(.enabled)
                }
            } header: {
                HeaderLabel("任意パスの認可取得", symbol: "key")
            } footer: {
                Text("worse_query／hotd0g 経路で認可を取得し、解放するまで保持します。取得できないパスはエラーコードと理由を表示します。危険パスへの書き込み認可は遮断します。")
            }

            Section {
                if heldHandles.isEmpty {
                    Text("保持中の認可はありません。")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(heldHandles) { item in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(item.path)
                                .font(.system(.caption, design: .monospaced))
                                .textSelection(.enabled)
                            HStack {
                                Text("ハンドル：\(item.handle)")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                Spacer()
                                Button("このパスを使う") {
                                    pathText = item.path
                                }
                                .font(.caption)
                                .buttonStyle(.borderless)
                                Button("解放", role: .destructive) {
                                    wq.releaseAccess(path: item.path)
                                    refreshHeld()
                                    lastResult = "解放しました：\(item.path)"
                                    lastSucceeded = true
                                }
                                .font(.caption)
                                .buttonStyle(.borderless)
                            }
                        }
                        .padding(.vertical, 2)
                    }
                }
                Button {
                    refreshHeld()
                } label: {
                    Label("保持中一覧を更新", systemImage: "arrow.clockwise")
                }
            } header: {
                HeaderLabel("保持中の認可（\(heldHandles.count)件）", symbol: "tray.full")
            } footer: {
                Text("他の画面が取得した認可も含まれます。解放すると、そのパスを使っている画面が読み書きできなくなる場合があります。")
            }

            Section {
                Button {
                    loadListing()
                } label: {
                    Label("フォルダ一覧を表示", systemImage: "folder")
                }
                .disabled(trimmedPath.isEmpty)
                if let listingNote {
                    Text(listingNote)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                ForEach(listing) { entry in
                    Button {
                        pathText = (trimmedPath as NSString).appendingPathComponent(entry.name)
                    } label: {
                        HStack {
                            Image(systemName: entry.isDirectory ? "folder.fill" : "doc")
                                .foregroundStyle(entry.isDirectory ? Color.accentColor : Color.secondary)
                            Text(entry.name)
                                .foregroundStyle(Color.primary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                            Spacer()
                            if !entry.isDirectory {
                                Text("\(entry.size) バイト")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            } header: {
                HeaderLabel("フォルダ一覧", symbol: "list.bullet")
            }

            Section {
                NavigationLink(destination: FileBrowserView(path: URL(fileURLWithPath: trimmedPath), shouldGrant: true)) {
                    Label("ファイルブラウザで開く", systemImage: "folder.badge.gearshape")
                }
                .disabled(trimmedPath.isEmpty)
                Button {
                    presentShareSheet(with: URL(fileURLWithPath: trimmedPath))
                } label: {
                    Label("共有シートで共有", systemImage: "square.and.arrow.up")
                }
                .disabled(trimmedPath.isEmpty)
            } header: {
                HeaderLabel("開く・共有", symbol: "square.and.arrow.up")
            } footer: {
                Text("ファイルブラウザ側でも認可取得を試みます。共有は読み取り可能な場合のみ成功します。")
            }
        }
        .navigationTitle("worse_query 生ツール")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { refreshHeld() }
    }

    private func refreshHeld() {
        heldHandles = wq.activeHandleSnapshot().map { HeldHandle(path: $0.path, handle: $0.handle) }
    }

    private func grant() {
        let path = trimmedPath
        guard !path.isEmpty else { return }
        if requireWrite, let blockedReason {
            lastSucceeded = false
            lastResult = "遮断しました：\(blockedReason)"
            return
        }
        isGranting = true
        lastResult = nil
        let write = requireWrite
        Task {
            let res = await wq.grantAccessAsync(path: path, requireWrite: write)
            isGranting = false
            lastSucceeded = res.0
            if res.0 {
                lastResult = "取得成功：ハンドル \(res.1)（\(write ? "読み書き" : "読み取り")）\(path)"
                Haptic.shared.notify(.success)
            } else {
                lastResult = "取得失敗：コード \(res.1)／\(res.2)"
                Haptic.shared.notify(.error)
            }
            refreshHeld()
        }
    }

    private func loadListing() {
        let path = trimmedPath
        listing = []
        listingNote = nil
        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: path, isDirectory: &isDir) else {
            listingNote = "パスが存在しないか、認可が無く見えません。先に認可を取得してください。"
            return
        }
        guard isDir.boolValue else {
            listingNote = "ファイルです。フォルダ一覧は表示できません。"
            return
        }
        do {
            let names = try fm.contentsOfDirectory(atPath: path).sorted()
            listing = names.map { name in
                let child = (path as NSString).appendingPathComponent(name)
                var childIsDir: ObjCBool = false
                _ = fm.fileExists(atPath: child, isDirectory: &childIsDir)
                let size = (try? fm.attributesOfItem(atPath: child)[.size] as? NSNumber)?.int64Value ?? 0
                return ListingEntry(id: child, name: name,
                                    isDirectory: childIsDir.boolValue, size: size)
            }
            listingNote = "\(listing.count)件を表示しています。項目をタップするとパス欄に入ります。"
        } catch {
            listingNote = "一覧を取得できません：\(error.localizedDescription)"
        }
    }

    /// OperationsView の blockedSystemPathReason 相当（書き込み系の遮断対象）。
    private static func blockedSystemPathReason(for url: URL) -> String? {
        let p = url.standardizedFileURL.path
        let lower = p.lowercased()
        let exactNames: Set<String> = [
            "com.apple.mobilegestalt.plist",
            "cloudconfigurationdetails.plist",
            "keychain-2.db",
            "truststore.sqlite3",
        ]
        if exactNames.contains(url.lastPathComponent.lowercased()) {
            return "ファイル \(url.lastPathComponent) は核心システム設定のため、書き込み認可の取得を遮断します。専用画面を使ってください。"
        }
        let forbiddenPrefixes = [
            "/system", "/private/preboot", "/usr", "/bin", "/sbin", "/dev",
            "/var/keychains", "/private/var/keychains", "/var/db", "/private/var/db",
        ]
        for pre in forbiddenPrefixes where lower == pre || lower.hasPrefix(pre + "/") {
            return "パス \(p) はシステム核心保護区のため、書き込み認可の取得を遮断します。"
        }
        return nil
    }
}
