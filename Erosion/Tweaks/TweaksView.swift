//
//  TweaksView.swift
//  Erosion
//
//  Created by lunginspector on 8/26/26.
//

import SwiftUI


struct TweaksView: View {
    var body: some View {
        NavigationStack {
            List {
                Section {
                    NavigationLink("オンライン壁紙カタログ", destination: WallpaperCatalogView())
                    NavigationLink("集大成ツール（容量・ハッシュ・プロファイル等）", destination: GestaltPlusToolsView())
                    NavigationLink("出典とライセンス", destination: GestaltPlusCreditsView())
                } header: {
                    HeaderLabel("Gestalt+ 集大成", symbol: "plus.circle")
                }

                Section {
                    NavigationLink("自定义锁屏壁纸", destination: PosterBoardView())
                    NavigationLink("拨号键盘美化", destination: KeypadView())
                    NavigationLink(Bi("原生铃声与桌面布局快照", "Custom Ringtones & Icon Layouts"), destination: MediaAndSpringBoardView())
                    NavigationLink(Bi("液态玻璃与帧率浮窗", "Liquid Glass & Metal HUD"), destination: GlobalPreferencesView())
                } header: {
                    HeaderLabel("外观与桌面定制", symbol: "paintbrush")
                }

                Section {
                    NavigationLink("应用与游戏存档管理", destination: AppDataBackupView())
                    NavigationLink("容器缓存扫描与清理", destination: CacheCleanerView())
                    NavigationLink(
                        Bi("开屏广告缓存精准锁死", "Splash Ad Cache Blocker (chmod)"),
                        destination: AdCacheBlockerView()
                    )
                } header: {
                    HeaderLabel("应用存档与空间清理", symbol: "externaldrive.badge.checkmark")
                }
                
                Section {
                    if raveSupported() || weOnADebugBuild {
                        NavigationLink(Bi("Misaka26／Nugget 功能", "Misaka26 / Nugget Features", "Misaka26／Nugget 機能"), destination: FeatureCatalogView())
                        NavigationLink("MobileGestalt 修改", destination: GestaltView())
                    }
                    NavigationLink(Bi("状态栏编辑", "Status Bar Editor", "ステータスバー編集"), destination: StatusBarEditorView())
                    NavigationLink(Bi("容器模板", "Container Templates", "コンテナ系テンプレート"), destination: ContainerTemplateView())
                    NavigationLink("系统配置与监管", destination: ConfigView())
                    NavigationLink("任意文件替换", destination: OperationsView())
                    NavigationLink("worse_query 生ツール", destination: WorseQueryAdvancedView())
                } header: {
                    HeaderLabel("系统底层", symbol: "gear")
                }

                Section {
                    NavigationLink(Bi("Apple 智能准入联检与报告解读", "AI Geo Tri-Check & Report Decoder"), destination: AppleIntelligenceDiagView())
                    NavigationLink(Bi("电池寿命与温控统计", "Battery & Thermal Telemetry"), destination: PowerTelemetryView())
                    NavigationLink(Bi("崩溃与杀后台日志", "Crash & Jetsam Logs"), destination: CrashDiagnosticsView())
                    NavigationLink(Bi("共享组分流规则导出", "Routing Rules & AppGroup Export"), destination: AppGroupHubView())
                    NavigationLink(Bi("语音备忘录提取与 AI 体检", "Voice Memos & AI Model Check"), destination: VoiceMemosAIView())
                } header: {
                    HeaderLabel(Bi("诊断与扩展工具", "Diagnostics & Extras"), symbol: "flask")
                }
            }
            .navigationTitle("機能")
        }
    }
}
