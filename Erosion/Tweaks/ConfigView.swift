//
//  ConfigView.swift
//  Erosion
//
//  Created by lunginspector on 8/21/26.
//

import SwiftUI


enum CNURL {
    static var sharedDevConfig = FSURL.configProfiles.appendingPathComponent("SharedDeviceConfiguration.plist")
    static var cloudConfig = FSURL.configProfiles.appendingPathComponent("CloudConfigurationDetails.plist")
    static var cloudConfigBackup = URL.documentsDirectory.appendingPathComponent("OriginalCloudConfigurationDetails.plist")
}

enum CNMsg {
    static var supWarning: String {
        Bi("在个人零售机上强写 IsSupervised=true 极易引发开机激活向导死锁（403 循环），护栏已永久禁用开启监管；若曾被其他工具写入残留，可在下方体检区一键清理。", "Forcing IsSupervised=true on retail devices frequently locks iOS in an infinite Setup Assistant Remote Management loop. Enabling fake supervision is permanently disabled; if an older tool left residue behind, use the scanner below to clean it safely.")
    }
    static var resetInfo: String {
        Bi("确认后将清除锁屏底部文字、资产铭牌并清理伪监管残留配置。", "Clears lock-screen footnote text, asset tags, and leftover fake supervision plists.")
    }
    static var assetTagInfo: String {
        Bi("使用系统原生 AssetTagInformation 字段，在锁屏底部与“关于本机”显示防丢联系方式或编号，不改动监管标记。", "Writes the native AssetTagInformation field to display lost-and-found contact info or an asset ID on the Lock Screen and in About without touching system binaries or supervision flags.")
    }
}

private enum CloudConfigAuditState {
    case clean
    case genuineMDM(org: String)
    case fakeSupervisionResidue(org: String)
}

struct ConfigView: View {
    @EnvironmentObject private var mgr: ErosionManager
    @AppStorage("autoRespring") var autoRespring = false
    @State private var ftCurrentDict = NSMutableDictionary()
    @State private var ccCurrentDict = NSMutableDictionary()
    @State private var footnoteText = ""
    @State private var assetTagText = ""
    @State private var supervised = false
    @State private var orgName = ""
    @State private var hasAccess = false
    @State private var auditState: CloudConfigAuditState = .clean
    @AppStorage("catalogDangerUnlock") private var dangerUnlock = false
    @State private var showSupConfirm1 = false
    @State private var showSupConfirm2 = false
    @State private var supStatus = ""
    
    var body: some View {
        List {
                Section {
                    VStack(spacing: 14) {
                        HStack {
                            Image(systemName: "flashlight.off.fill")
                                .resizable()
                                .scaledToFit()
                                .frame(width: 26, height: 26)
                                .padding()
                                .modifier(QuickActionBackground())
                            Spacer()
                            Image(systemName: "camera.fill")
                                .resizable()
                                .scaledToFit()
                                .frame(width: 26, height: 26)
                                .padding()
                                .modifier(QuickActionBackground())
                        }
                        .padding(.horizontal, 35)
                        
                        VStack(spacing: 2) {
                            if !assetTagText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                Text(assetTagText)
                                    .font(.system(size: 8.5, weight: .medium))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            Text(footnoteText)
                                .font(.system(size: 9))
                                .frame(height: 10)
                            Capsule()
                                .frame(width: 145, height: 4)
                        }
                    }
                    .padding(.top, 25)
                    .padding(.bottom, 10)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(
                        Group {
                            Image("solarium")
                                .resizable()
                                .scaledToFill()
                                .offset(y: 10)
                        }
                    )
                    
                    TextField(Bi("自定义锁屏底部文字", "Custom Lock Screen Footnote"), text: $footnoteText)
                }

                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(Bi("锁屏设备铭牌", "Lock Screen Asset Tag"))
                                .font(.subheadline.weight(.medium))
                            Spacer()
                            Button {
                                Alertinator.shared.alert(title: Bi("锁屏设备铭牌", "Lock Screen Asset Tag"), body: CNMsg.assetTagInfo)
                            } label: {
                                Image(systemName: "info.circle")
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.borderless)
                        }
                        TextField(Bi("输入防丢联系方式或备注", "Lost & found contact or asset note"), text: $assetTagText)
                            .font(.subheadline)
                        HStack(spacing: 8) {
                            Button("填入防丢模板") {
                                assetTagText = L("拾获请致电机主 · 感谢归还")
                            }
                            .font(.caption)
                            .buttonStyle(.bordered)

                            Button("填入设备标识") {
                                assetTagText = "\(UIDevice.current.name) · iOS \(UIDevice.current.systemVersion)"
                            }
                            .font(.caption)
                            .buttonStyle(.bordered)

                            if !assetTagText.isEmpty {
                                Button("清空", role: .destructive) {
                                    assetTagText = ""
                                }
                                .font(.caption)
                                .buttonStyle(.bordered)
                            }
                        }
                    }
                    .padding(.vertical, 2)
                } header: {
                    HeaderLabel(Bi("防丢铭牌", "Asset Tag"), symbol: "tag")
                } footer: {
                    Text(Bi("留空并点击“应用”即可移除。", "Leave blank and tap Apply to clear."))
                }
                
                Section {
                    // Gestalt+: 監視モード切替（Regitela系）。危険項目解錠＋二重確認の奥。
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("監視モード（Supervised）")
                                .font(.subheadline.weight(.medium))
                            Spacer()
                            Text(supervised ? "ON" : "OFF")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(supervised ? .orange : .secondary)
                        }
                        Text("個人用端末で IsSupervised=true を書くと、アクティベーション／セットアップ画面の無限ループ（403）に陥る危険があります。MDM管理下の端末では無効です。変更前の状態をバックアップし、復元導線を用意したうえで、二重確認を経た場合のみ書き込みます。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        if case .genuineMDM = auditState {
                            Text("MDM管理下のため変更できません。")
                                .font(.caption).foregroundStyle(.orange)
                        } else if !dangerUnlock {
                            Text("危険項目の解錠がOFFのため変更できません（機能カタログ画面で解錠）。")
                                .font(.caption).foregroundStyle(.orange)
                        } else {
                            TextField("組織名（任意）", text: $orgName)
                                .font(.subheadline)
                            HStack(spacing: 8) {
                                Button(supervised ? "監視モードをOFFにする" : "監視モードをONにする",
                                       role: supervised ? nil : .destructive) {
                                    showSupConfirm1 = true
                                }
                                .buttonStyle(.borderedProminent)
                                .disabled(!hasAccess)
                                Button("変更前の状態へ復元") { restorePreSupervision() }
                                    .buttonStyle(.bordered)
                                    .disabled(!hasAccess)
                            }
                        }
                        if !supStatus.isEmpty {
                            Text(supStatus).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .alert("監視モードを変更しますか？（1/2）", isPresented: $showSupConfirm1) {
                        Button("キャンセル", role: .cancel) {}
                        Button("危険を理解した", role: .destructive) { showSupConfirm2 = true }
                    } message: {
                        Text("アクティベーション無限ループに陥り、復元が必要になる可能性があります。完全バックアップがあることを確認してください。")
                    }
                    .alert("本当に実行しますか？（2/2）", isPresented: $showSupConfirm2) {
                        Button("キャンセル", role: .cancel) {}
                        Button("実行する", role: .destructive) { applySupervision(!supervised) }
                    } message: {
                        Text(supervised
                             ? "IsSupervised を false に書き換えます。反映には設定アプリの終了または再起動が必要です。"
                             : "IsSupervised を true に書き換えます。反映には設定アプリの終了または再起動が必要です。")
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Image(systemName: auditIconName)
                                .foregroundStyle(auditAccentColor)
                            Text(Bi("伪监管残留检查", "Fake Supervision Check"))
                                .font(.subheadline.weight(.semibold))
                            Spacer()
                            Text(auditBadgeText)
                                .font(.caption2.weight(.semibold))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(auditAccentColor.opacity(0.15), in: Capsule())
                                .foregroundStyle(auditAccentColor)
                        }
                        if case .fakeSupervisionResidue = auditState {
                            Text(auditDetailText)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        } else if case .genuineMDM = auditState {
                            Text(auditDetailText)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }

                        if case .fakeSupervisionResidue = auditState {
                            Button(role: .destructive) {
                                cleanFakeSupervisionOnly()
                            } label: {
                                Label(Bi("清除伪监管残留", "Remove Fake Supervision Residue"), systemImage: "shield.lefthalf.filled.badge.checkmark")
                                    .font(.footnote.weight(.medium))
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(.red)
                            .padding(.top, 2)
                        }
                    }
                    .padding(.vertical, 3)
                } header: {
                    HeaderLabel(Bi("监管状态", "Supervision"), symbol: "eye")
                }
            }
            .navigationTitle("システム設定と監視モード")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        Alertinator.shared.alert(title: L("确定要重置配置修改吗？"), body: CNMsg.resetInfo, actionLabel: L("确认"), action: {
                            reset()
                        })
                    } label: {
                        Label("恢复默认", systemImage: "gobackward")
                            .labelStyle(.iconOnly)
                    }
                    .disabled(!hasAccess)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("应用", role: .adaptiveConfirm) {
                        apply()
                    }
                    .disabled(!hasAccess)
                }
            }
            .onAppear {
                doSetup()
            }
    }
    
    private static func isGenuineMDMCloudConfig(_ dict: NSDictionary) -> Bool {
        let mdmKeys = [
            "ConfigurationSource",
            "PostSetupProfileWasInstalled",
            "AwaitDeviceConfigured",
            "CloudConfigurationUIComplete",
            "ConfigurationURL",
            "AnchorCertificates",
            "SupervisorHostCertificates"
        ]
        for key in mdmKeys where dict[key] != nil {
            return true
        }
        let allKeys = Set(dict.allKeys.compactMap { $0 as? String })
        let fakeOnlyKeys: Set<String> = ["IsSupervised", "OrganizationName"]
        return !allKeys.subtracting(fakeOnlyKeys).isEmpty
    }
    
    private func doSetup() {
        if fm.isWritableFile(atPath: FSURL.configProfiles.path) {
            hasAccess = true
        } else {
            let res = wq.grantAccess(path: FSURL.configProfiles.path)
            hasAccess = res.0
            if !res.0 {
                Alertinator.shared.alert(title: L("获取写入权限失败！"), body: AppMsg.opFailed)
                return
            }
        }
        if UserDefaults.standard.object(forKey: "cn_cloud_config_originally_existed") == nil {
            var genuineExisted = false
            if fm.fileExists(atPath: CNURL.cloudConfig.path),
               let existingDict = NSDictionary(contentsOf: CNURL.cloudConfig),
               Self.isGenuineMDMCloudConfig(existingDict) {
                genuineExisted = true
            }
            UserDefaults.standard.set(genuineExisted, forKey: "cn_cloud_config_originally_existed")
            if genuineExisted && !fm.fileExists(atPath: CNURL.cloudConfigBackup.path) {
                try? fm.copyItem(at: CNURL.cloudConfig, to: CNURL.cloudConfigBackup)
                mgExcludeFromCloudBackup(CNURL.cloudConfigBackup)
            }
        }
        loadData()
    }
    
    private var auditIconName: String {
        switch auditState {
        case .clean: return "checkmark.shield.fill"
        case .genuineMDM: return "building.2.crop.circle.fill"
        case .fakeSupervisionResidue: return "exclamationmark.triangle.fill"
        }
    }

    private var auditAccentColor: Color {
        switch auditState {
        case .clean: return .green
        case .genuineMDM: return .blue
        case .fakeSupervisionResidue: return .red
        }
    }

    private var auditBadgeText: String {
        switch auditState {
        case .clean: return L("安全无残留")
        case .genuineMDM: return L("合法企业 MDM")
        case .fakeSupervisionResidue: return L("高危伪监管残留")
        }
    }

    private var auditDetailText: String {
        switch auditState {
        case .clean:
            return L("未检测到伪造的 CloudConfigurationDetails.plist 文件，系统升级或重启后不会触发 Setup Assistant 403 远程管理向导死循环。")
        case .genuineMDM(let org):
            let displayOrg = org.isEmpty ? L("企业/教育机构") : org
            return L("检测到包含完整证书锚点的合法 MDM 配置（\(displayOrg)），防白苹果护栏已自动保护该原始文件不被误删。")
        case .fakeSupervisionResidue(let org):
            let suffix = org.isEmpty ? "" : L("（残留组织名：\(org)）")
            return L("检测到仅含 IsSupervised/OrganizationName 而缺失 MDM 证书链的第三方伪监管文件\(suffix)！在 OTA 升级后极易触发激活向导 403 死锁，建议立即点击下方按钮清除。")
        }
    }

    private func loadData() {
        if fm.fileExists(atPath: CNURL.sharedDevConfig.path),
           let ftDict = NSMutableDictionary(contentsOf: CNURL.sharedDevConfig) {
            ftCurrentDict = ftDict
            footnoteText = ftDict["LockScreenFootnote"] as? String ?? ""
            assetTagText = ftDict["AssetTagInformation"] as? String ?? ""
        } else {
            ftCurrentDict = NSMutableDictionary()
            footnoteText = ""
            assetTagText = ""
        }
        if fm.fileExists(atPath: CNURL.cloudConfig.path),
           let ccDict = NSMutableDictionary(contentsOf: CNURL.cloudConfig) {
            ccCurrentDict = ccDict
            supervised = ccDict["IsSupervised"] as? Bool ?? false
            orgName = ccDict["OrganizationName"] as? String ?? ""
            if Self.isGenuineMDMCloudConfig(ccDict) {
                auditState = .genuineMDM(org: orgName)
            } else {
                auditState = .fakeSupervisionResidue(org: orgName)
            }
        } else {
            ccCurrentDict = NSMutableDictionary()
            supervised = false
            orgName = ""
            auditState = .clean
        }
    }


    private var preSupervisionBackupURL: URL {
        URL.documentsDirectory.appendingPathComponent("PreSupervisionCloudConfigurationDetails.plist")
    }

    private func applySupervision(_ enable: Bool) {
        if case .genuineMDM = auditState {
            supStatus = "MDM管理下のため変更できません。"
            return
        }
        do {
            // 変更前スナップショット（初回のみ上書きしない）
            if !fm.fileExists(atPath: preSupervisionBackupURL.path) {
                if fm.fileExists(atPath: CNURL.cloudConfig.path) {
                    try fm.copyItem(at: CNURL.cloudConfig, to: preSupervisionBackupURL)
                    UserDefaults.standard.set(true, forKey: "gestaltplus_pre_supervision_existed")
                } else {
                    UserDefaults.standard.set(false, forKey: "gestaltplus_pre_supervision_existed")
                }
                mgExcludeFromCloudBackup(preSupervisionBackupURL)
            }
            let dict = NSMutableDictionary(dictionary: ccCurrentDict)
            dict["IsSupervised"] = enable
            let trimmedOrg = orgName.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmedOrg.isEmpty {
                dict.removeObject(forKey: "OrganizationName")
            } else {
                dict["OrganizationName"] = trimmedOrg
            }
            let data = try PropertyListSerialization.data(fromPropertyList: dict, format: .binary, options: 0)
            try fm.createDirectory(at: FSURL.configProfiles, withIntermediateDirectories: true)
            if fm.fileExists(atPath: CNURL.cloudConfig.path) {
                let res = writeFileAtomically(data, to: CNURL.cloudConfig)
                if !res.0 { throw res.1 }
            } else {
                try data.write(to: CNURL.cloudConfig, options: .atomic)
            }
            // 読回検証、失敗時はロールバック
            let readback = NSDictionary(contentsOf: CNURL.cloudConfig)
            guard (readback?["IsSupervised"] as? Bool) == enable else {
                restorePreSupervision()
                supStatus = "読回検証に失敗したため、変更前の状態へ戻しました。"
                return
            }
            Haptic.shared.play(.soft)
            loadData()
            supStatus = enable
                ? "監視モードをONにしました。設定アプリを終了するか再起動して反映を確認してください。異常時は「変更前の状態へ復元」を使ってください。"
                : "監視モードをOFFにしました。設定アプリを終了するか再起動して反映を確認してください。"
        } catch {
            supStatus = "書き込み失敗: \(error.localizedDescription)"
        }
    }

    private func restorePreSupervision() {
        do {
            let existed = UserDefaults.standard.bool(forKey: "gestaltplus_pre_supervision_existed")
            if existed, fm.fileExists(atPath: preSupervisionBackupURL.path) {
                let data = try Data(contentsOf: preSupervisionBackupURL)
                if fm.fileExists(atPath: CNURL.cloudConfig.path) {
                    let res = writeFileAtomically(data, to: CNURL.cloudConfig)
                    if !res.0 { throw res.1 }
                } else {
                    try data.write(to: CNURL.cloudConfig, options: .atomic)
                }
            } else if fm.fileExists(atPath: CNURL.cloudConfig.path),
                      let current = NSDictionary(contentsOf: CNURL.cloudConfig),
                      !Self.isGenuineMDMCloudConfig(current) {
                try fm.removeItem(at: CNURL.cloudConfig)
            }
            loadData()
            supStatus = "変更前の状態へ復元しました。設定アプリを終了するか再起動してください。"
        } catch {
            supStatus = "復元失敗: \(error.localizedDescription)"
        }
    }

    private func cleanFakeSupervisionOnly() {
        do {
            guard fm.fileExists(atPath: CNURL.cloudConfig.path),
                  let currentDict = NSDictionary(contentsOf: CNURL.cloudConfig),
                  !Self.isGenuineMDMCloudConfig(currentDict) else {
                loadData()
                return
            }
            try fm.removeItem(at: CNURL.cloudConfig)
            try? fm.removeItem(at: CNURL.cloudConfigBackup)
            UserDefaults.standard.set(false, forKey: "cn_cloud_config_originally_existed")
            Haptic.shared.play(.soft)
            loadData()
            Alertinator.shared.alert(
                title: L("已清除伪监管残留！"),
                body: L("已安全移除伪造的 CloudConfigurationDetails.plist 并保留你的锁屏底部文字与资产铭牌配置。\n\(AppMsg.applied)"),
                actionLabel: L("立即注销"),
                action: { mgr.shouldRespring = true }
            )
        } catch {
            Alertinator.shared.alert(title: L("清理伪监管残留失败！"), body: error.localizedDescription)
        }
    }
    
    private func apply() {
        let ftDict = NSMutableDictionary(dictionary: ftCurrentDict)
        let trimmedFootnote = footnoteText.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedAssetTag = assetTagText.trimmingCharacters(in: .whitespacesAndNewlines)

        if trimmedFootnote.isEmpty {
            ftDict.removeObject(forKey: "LockScreenFootnote")
        } else {
            ftDict["LockScreenFootnote"] = footnoteText
        }

        if trimmedAssetTag.isEmpty {
            ftDict.removeObject(forKey: "AssetTagInformation")
        } else {
            ftDict["AssetTagInformation"] = trimmedAssetTag
        }

        do {
            try fm.createDirectory(at: FSURL.configProfiles, withIntermediateDirectories: true)
            if ftDict.count == 0 {
                if fm.fileExists(atPath: CNURL.sharedDevConfig.path) {
                    try fm.removeItem(at: CNURL.sharedDevConfig)
                }
            } else {
                let ftData = try PropertyListSerialization.data(fromPropertyList: ftDict, format: .binary, options: 0)
                if fm.fileExists(atPath: CNURL.sharedDevConfig.path) {
                    let res = writeFileAtomically(ftData, to: CNURL.sharedDevConfig)
                    if !res.0 {
                        throw res.1
                    }
                } else {
                    try ftData.write(to: CNURL.sharedDevConfig, options: .atomic)
                }
            }
            ftCurrentDict = ftDict
            print("(cn) successfully applied footnote & asset tag tweak safely!")
            Haptic.shared.play(.soft)
            if autoRespring {
                mgr.shouldRespring = true
            } else {
                Alertinator.shared.alert(title: L("系统配置修改已成功应用！"), body: AppMsg.applied, actionLabel: L("立即注销"), action: { mgr.shouldRespring = true })
            }
        } catch {
            print("(cn) failed to write config files: \(error.localizedDescription)")
            Alertinator.shared.alert(title: L("应用修改失败！"), body: "\(error.localizedDescription)")
        }
    }
    
    static func resetSystemConfigSafely() throws {
        if !fm.isWritableFile(atPath: FSURL.configProfiles.path) {
            _ = wq.grantAccess(path: FSURL.configProfiles.path)
        }
        if fm.fileExists(atPath: CNURL.sharedDevConfig.path) {
            try fm.removeItem(at: CNURL.sharedDevConfig)
        }
        let originallyExisted = UserDefaults.standard.bool(forKey: "cn_cloud_config_originally_existed")
        if originallyExisted,
           fm.fileExists(atPath: CNURL.cloudConfigBackup.path),
           let backupDict = NSDictionary(contentsOf: CNURL.cloudConfigBackup),
           Self.isGenuineMDMCloudConfig(backupDict) {
            let backupData = try Data(contentsOf: CNURL.cloudConfigBackup)
            if fm.fileExists(atPath: CNURL.cloudConfig.path) {
                let res = writeFileAtomically(backupData, to: CNURL.cloudConfig)
                if !res.0 { throw res.1 }
            } else {
                try backupData.write(to: CNURL.cloudConfig, options: .atomic)
            }
        } else if fm.fileExists(atPath: CNURL.cloudConfig.path) {
            if let currentDict = NSDictionary(contentsOf: CNURL.cloudConfig),
               !Self.isGenuineMDMCloudConfig(currentDict) {
                // Remove fake supervision plist left by older Erosion versions (SEC-M4-01)
                try fm.removeItem(at: CNURL.cloudConfig)
                try? fm.removeItem(at: CNURL.cloudConfigBackup)
                UserDefaults.standard.set(false, forKey: "cn_cloud_config_originally_existed")
            } else if !originallyExisted {
                try fm.removeItem(at: CNURL.cloudConfig)
            }
        }
    }

    private func reset() {
        do {
            try Self.resetSystemConfigSafely()
            print("(cn) successfully reset config tweaks!")
            Haptic.shared.play(.soft)
            loadData()
            footnoteText = ""
            assetTagText = ""
            Alertinator.shared.alert(title: L("系统配置修改已成功重置！"), body: AppMsg.applied, actionLabel: L("立即注销"), action: { mgr.shouldRespring = true })
        } catch {
            print("(cn) failed to reset config files: \(error.localizedDescription)")
            Alertinator.shared.alert(title: L("重置修改失败！"), body: "\(error.localizedDescription)")
        }
    }
}

// MARK: ui
struct QuickActionBackground: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 19.0, *) {
            content
                .glassEffect(.clear.interactive(), in: .circle)
        } else {
            content
                .background(.ultraThinMaterial, in: .circle)
        }
    }
}
