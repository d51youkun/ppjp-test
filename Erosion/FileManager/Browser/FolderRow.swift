//
//  FolderRow.swift
//  AccessiblePlus
//
//  Created by lunginspector on 5/20/26.
//

import SwiftUI
import QuickLook
import ZIPFoundation

struct FolderRow: View {
    @EnvironmentObject var mgr: ErosionManager
    var file: FileItem
    var shouldGrant: Bool
    var isContainer: Bool = false
    var isSelecting: Bool = false
    var isSelected: Bool = false
    var measuredSize: Int64? = nil
    var onToggleSelect: (() -> Void)? = nil
    var onBusyChange: ((String?) -> Void)? = nil
    
    @State private var previewURL: URL?
    
    @State private var showInfo = false
    @State private var showWiFiShare = false
    
    var body: some View {
        Group {
            if isSelecting {
                Button {
                    onToggleSelect?()
                } label: {
                    HStack(spacing: isSolariumUI() ? 12 : 10) {
                        Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                            .font(.title3)
                            .foregroundStyle(isSelected ? Color.accentColor : Color.secondary)
                            .frame(width: 24, alignment: .center)

                        Image(systemName: "folder")
                            .frame(width: 20, alignment: .center)
                            .foregroundStyle(file.hidden ? .secondary : .primary)

                        Text(file.name)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .foregroundStyle(file.hidden ? .secondary : .primary)

                        Spacer()

                        if let measuredSize {
                            Text(FastFileMetaCache.formatBytes(measuredSize))
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .contentShape(Rectangle())
                }
            } else {
                NavigationLink(destination: FileBrowserView(path: file.destURL, shouldGrant: shouldGrant)) {
                    HStack(spacing: isSolariumUI() ? 12 : 10) {
                        Group {
                            Image(systemName: "folder")
                                .frame(width: 20, alignment: .center)
                                .foregroundStyle(file.hidden ? .secondary : .primary)
                            Text(file.name)
                                .lineLimit(1)
                                .truncationMode(.middle)
                                .foregroundStyle(file.hidden ? .secondary : .primary)
                        }
                        
                        Spacer()

                        if let measuredSize {
                            Text(FastFileMetaCache.formatBytes(measuredSize))
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                        
                        Button {
                            showInfo.toggle()
                        } label: {
                            Image(systemName: "info.circle")
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(file.hidden ? .secondary : .primary)
                    }
                }
            }
        }
        .foregroundStyle(Color(.label))
        .sheet(isPresented: $showInfo) {
            InfoViewer(file)
        }
        .sheet(isPresented: $showWiFiShare) {
            WiFiShareSheet(rootURL: file.destURL)
        }
        .quickLookPreview($previewURL)
        .contextMenu {
            if !isContainer && !isSelecting {
                Button {
                    previewURL = file.fileURL
                } label: {
                    Label("快速查看", systemImage: "eye")
                }
                
                Divider()
                
                Button {
                    showInfo.toggle()
                } label: {
                    Label("显示简介", systemImage: "info.circle")
                }

                if !FileSafetyGuard.isContainerRootOrSystemRoot(file.fileURL) {
                    Button {
                        promptRename()
                    } label: {
                        Label("重命名", systemImage: "pencil")
                    }
                }
                
                Button {
                    runZip()
                } label: {
                    Label("压缩为 ZIP", systemImage: "archivebox")
                }
                
                Divider()
                
                Button {
                    runShare()
                } label: {
                    Label("分享", systemImage: "square.and.arrow.up")
                }

                Button {
                    showWiFiShare = true
                } label: {
                    Label(
                        Bi("Wi-Fi 无线传输", "Wi-Fi File Sharing"),
                        systemImage: "wifi"
                    )
                }

                if AdCustomWatchStore.shared.canAddAsCustomTarget(url: file.fileURL, owner: file.owner) {
                    let isWatched = AdCustomWatchStore.shared.contains(url: file.fileURL)
                    Button {
                        if isWatched {
                            AdCustomWatchStore.shared.remove(fullPath: file.fileURL.path)
                            Haptic.shared.play(.soft)
                        } else {
                            let canon = AdCustomWatchStore.canonicalVarPath(file.fileURL.standardizedFileURL.path)
                            AdCustomWatchStore.shared.addValidatedRule(canonicalPath: canon)
                            Haptic.shared.notify(.success)
                            Alertinator.shared.alert(
                                title: Bi("已加入广告锁死列表", "Added to Ad Blocker"),
                                body: Bi("已收藏目录「\(file.name)」，可在「开屏广告缓存精准锁死」页直接管理或一键锁死。", "Manage or lock \"\(file.name)\" anytime in Splash Ad Blocker.", "フォルダ「\(file.name)」をお気に入りに追加しました。「起動時広告キャッシュ精密ロック」ページで直接管理したり、一括ロックしたりできます。")
                            )
                        }
                    } label: {
                        Label(
                            isWatched
                                ? (Bi("移出广告锁死列表", "Remove from Ad Blocker"))
                                : (Bi("加入广告锁死列表", "Add to Ad Blocker")),
                            systemImage: isWatched ? "lock.slash" : "lock.shield"
                        )
                    }
                }

                if AdWhitelistStore.shared.canWhitelistPath(url: file.fileURL, owner: file.owner) {
                    let isWhitelisted = AdWhitelistStore.shared.containsExactPath(file.fileURL)
                    Button {
                        if isWhitelisted {
                            AdWhitelistStore.shared.removeExactPath(file.fileURL.path)
                            Haptic.shared.play(.soft)
                        } else {
                            let canon = AdCustomWatchStore.canonicalVarPath(file.fileURL.standardizedFileURL.path)
                            AdWhitelistStore.shared.addPathRule(rawPath: canon)
                            Haptic.shared.notify(.success)
                            Alertinator.shared.alert(
                                title: Bi("已加入广告白名单", "Added to Ad Whitelist"),
                                body: Bi("目录「\(file.name)」已加入广告锁定白名单，执行一键全锁时会自动跳过。", "\"\(file.name)\" will be skipped by global Lock All in Splash Ad Blocker.", "フォルダ「\(file.name)」を広告ロックのホワイトリストに追加しました。一括全ロック実行時に自動でスキップされます。")
                            )
                        }
                    } label: {
                        Label(
                            isWhitelisted
                                ? (Bi("移出广告白名单", "Remove from Ad Whitelist"))
                                : (Bi("加入广告白名单", "Add to Ad Whitelist")),
                            systemImage: isWhitelisted ? "shield.slash" : "checkmark.shield"
                        )
                    }
                }
                
                Divider()
                
                Button(role: .destructive) {
                    promptDelete()
                } label: {
                    Label("删除", systemImage: "trash")
                }
            }
        }
    }

    // MARK: - Actions

    private func promptRename() {
        let targetURL = file.fileURL
        if let reason = FileSafetyGuard.protectionReason(for: targetURL, operation: .rename) {
            Alertinator.shared.alert(
                title: Bi("受保护目录", "Protected Folder"),
                body: reason
            )
            return
        }
        Alertinator.shared.prompt(
            title: Bi("请输入新的文件夹名称：", "Enter new folder name:"),
            placeholder: file.name,
            text: file.name
        ) { result in
            guard let name = result?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty else { return }
            await MainActor.run {
                onBusyChange?(Bi("正在重命名文件夹…", "Renaming folder..."))
            }
            let outcome = await Task.detached(priority: .userInitiated) {
                await renameItemDetailed(targetURL, to: name)
            }.value
            await MainActor.run {
                onBusyChange?(nil)
                switch outcome {
                case .success:
                    Haptic.shared.notify(.success)
                    mgr.refreshFiles.toggle()
                case .failure(let error):
                    Haptic.shared.notify(.error)
                    Alertinator.shared.alert(
                        title: Bi("重命名文件夹失败！", "Failed to Rename Folder"),
                        body: error.localizedDescription
                    )
                }
            }
        }
    }

    private func runZip() {
        let sourceURL = file.fileURL
        let parentDir = sourceURL.deletingLastPathComponent()
        onBusyChange?(Bi("正在压缩 \(file.name)…", "Compressing \(file.name)...", "\(file.name) を圧縮中…"))
        Task.detached(priority: .userInitiated) {
            let outcome = await zipItemsDetailed([sourceURL], in: parentDir)
            await MainActor.run {
                onBusyChange?(nil)
                switch outcome {
                case .success:
                    Haptic.shared.notify(.success)
                    mgr.refreshFiles.toggle()
                case .failure(let error):
                    Haptic.shared.notify(.error)
                    Alertinator.shared.alert(title: L("压缩文件夹失败！"), body: error.localizedDescription)
                }
            }
        }
    }

    private func runShare() {
        let sourceURL = file.fileURL
        onBusyChange?(Bi("正在打包准备分享…", "Preparing folder to share..."))
        Task.detached(priority: .userInitiated) {
            let res = makeTempItems([sourceURL])
            await MainActor.run {
                onBusyChange?(nil)
                switch res {
                case .success(let urls):
                    presentShareSheet(with: urls)
                case .failure(let error):
                    Alertinator.shared.alert(
                        title: Bi("分享失败", "Share Failed"),
                        body: error.localizedDescription
                    )
                }
            }
        }
    }

    private func promptDelete() {
        let targetURL = file.fileURL
        if let reason = FileSafetyGuard.protectionReason(for: targetURL, operation: .delete) {
            Alertinator.shared.alert(
                title: Bi("受保护目录", "Protected Folder"),
                body: reason
            )
            return
        }

        Alertinator.shared.confirmDestructive(
            title: Bi("确认删除文件夹？", "Delete Folder?"),
            body: Bi("确定要永久删除文件夹「\(file.name)」及其内部全部内容吗？此操作无法撤销。", "Permanently delete \"\(file.name)\" and all files inside it? This action cannot be undone.", "フォルダ「\(file.name)」とその中のすべての内容を完全に削除しますか？この操作は取り消せません。"),
            destructiveLabel: Bi("删除", "Delete")
        ) {
            onBusyChange?(Bi("正在删除 \(file.name)…", "Deleting \(file.name)...", "\(file.name) を削除中…"))
            Task.detached(priority: .userInitiated) {
                let report = await deleteItemsDetailed([targetURL])
                await MainActor.run {
                    onBusyChange?(nil)
                    if report.hasFailures {
                        Haptic.shared.notify(.error)
                        Alertinator.shared.alert(
                            title: Bi("删除文件夹失败！", "Failed to Delete Folder"),
                            body: report.failures.first?.reason ?? Errors.checkLogs
                        )
                    } else {
                        Haptic.shared.notify(.success)
                        mgr.refreshFiles.toggle()
                    }
                }
            }
        }
    }
}
