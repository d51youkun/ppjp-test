//
//  ErosionApp.swift
//  Erosion
//
//  Created by lunginspector on 8/14/26.
//

import SwiftUI
import Combine
import UniformTypeIdentifiers

let device = UIDevice.current
let fm = FileManager.default
var weOnADebugBuild = false
var pipe = Pipe()
var sema = DispatchSemaphore(value: 0)

@main
struct ErosionApp: App {
    @StateObject private var mgr = ErosionManager.shared
    @StateObject private var langMgr = LocalizationManager.shared
    @State private var currentTab = 0
    @State private var didBootstrapLogs = false
    
    init() {
        // 2.2.8: 希望状態・再適用・戻り検出・永続化は全廃。
        // 旧希望状態データは破棄するだけ（書き込みなし）。
        LegacyDesiredStateCleanup.discardIfPresent()
        UserDefaults.standard.register(defaults: [
            "mgWriteAtomically": true,
            "maxInode": 15000000
        ])
        if !UserDefaults.standard.bool(forKey: "mgAtomicDefaultMigrated") {
            UserDefaults.standard.set(true, forKey: "mgWriteAtomically")
            UserDefaults.standard.set(true, forKey: "mgAtomicDefaultMigrated")
        }
        
        setvbuf(stdout, nil, _IONBF, 0)
        dup2(pipe.fileHandleForWriting.fileDescriptor, STDOUT_FILENO)
        
        // fix file picker
        let fixMethod = class_getInstanceMethod(UIDocumentPickerViewController.self, #selector(UIDocumentPickerViewController.fix_init(forOpeningContentTypes:asCopy:)))!
        let origMethod = class_getInstanceMethod(UIDocumentPickerViewController.self, #selector(UIDocumentPickerViewController.init(forOpeningContentTypes:asCopy:)))!
        method_exchangeImplementations(origMethod, fixMethod)
        
        #if DEBUG
        weOnADebugBuild = true
        #else
        weOnADebugBuild = false
        #endif
    }
    
    var body: some Scene {
        WindowGroup {
            GestaltPlusRootView()
            .id(langMgr.refreshID)
            .environment(\.locale, langMgr.effectiveLocale)
            .environmentObject(mgr)
            .onAppear {
                guard !didBootstrapLogs else { return }
                didBootstrapLogs = true
                pipe.fileHandleForReading.readabilityHandler = { fh in
                    let data = fh.availableData
                    
                    if data.isEmpty {
                        fh.readabilityHandler = nil
                        sema.signal()
                        return
                    }
                    
                    guard let text = String(data: data, encoding: .utf8) else {
                        return
                    }
                    
                    DispatchQueue.main.async {
                        mgr.logOutput.append(text)
                    }
                }
                print("")
                print("[*] Gestalt+ v\(AppInfo.appVersion) (\(build))")
                print(L("[*] 运行环境：\(UIDevice.current.systemName) \(UIDevice.current.systemVersion)，设备标识符：\(machineName()) (\(buildNumber()))"))
                if !isSupported() && !weOnADebugBuild {
                    Alertinator.shared.alert(title: L("当前 \(device.systemName) 版本暂不支持！"), body: AppMsg.unsupported, showCancel: false, actionLabel: "退出", action: { exitinator() })
                }
                group = wq.getAppGroup()
                print(L("(wq) 当前使用 App Group：\(group)"))
                if isSplorkRouteActive() {
                    print(Bi("[*] (splork) 当前系统已修复 worse_query，沙盒授权自动切换至 Splork (hotd0g) 兼容通道。", "[*] (splork) worse_query is patched on this OS build; sandbox access uses the Splork (hotd0g) route."))
                } else {
                    print(Bi("[*] (wq) 容器路径使用 worse_query 通道，非容器 /var/mobile/Library 与 Media 自动混合走 Splork 通道。", "[*] (wq) Sandbox access uses worse_query for containers, with hybrid Splork routing for /var/mobile/Library & Media."))
                }
                if isRunningInLiveContainer() {
                    print(Bi("[!] (lc) 当前运行在 LiveContainer 内，若遇容器授权失败，请在 LiveContainer 应用设置中检查宿主 App Group 配置，或使用独立侧载安装。", "[!] (lc) Currently running inside LiveContainer: if container authorization fails, check host App Group settings in LiveContainer or install standalone."))
                }
            }
            .overlay {
                if mgr.shouldRespring {
                    RespringView()
                        .brightness(-1.0)
                        .ignoresSafeArea()
                }
            }
        }
    }
}

extension UIDocumentPickerViewController {
    @objc func fix_init(forOpeningContentTypes contentTypes: [UTType], asCopy: Bool) -> UIDocumentPickerViewController {
        return fix_init(forOpeningContentTypes: contentTypes, asCopy: true)
    }
}
