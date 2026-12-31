//
//  StatusBarEditorView.swift
//  Erosion
//
//  Nugget のステータスバー編集に相当する機能の自前実装（1.1.0）。
//  Nugget は AGPL-3.0 で配送経路が partial restore のためコードは写さず、
//  statusBarOverrides ファイルの構造体レイアウトという事実だけを
//  仕様参照して、オフセットを自前で定義している。
//
//  書き込み先: /private/var/mobile/Library/SpringBoard/statusBarOverrides
//  （hotd0g／worse_query の到達範囲。到達できない場合は理由を表示する）
//  安全装置: 初回バックアップ（上書きしない）、変更前スナップショット、
//  差分プレビュー、読回検証、失敗時自動ロールバック、ワンタップ復元。
//

import SwiftUI
import UIKit
import CryptoKit

/// StatusBarOverrideData のレイアウト（arm64、リトルエンディアン）。
/// values は先頭から 64 バイト目、全体は 3952 バイト。
private enum SBLayout {
    static let totalSize = 3952
    static let valuesOffset = 64

    // override フラグ（ビットフィールド）
    static let overrideBitsWord0 = 48 // 32bit ワード
    static let overrideBitsWord1 = 56

    // values 内オフセット（valuesOffset を足して使う）
    static let itemIsEnabled = 0          // bool[46]
    static let timeString = 46            // char[64]
    static let shortTimeString = 110      // char[64]
    static let dateString = 174           // char[256]
    static let gsmBars = 440              // int
    static let secondaryGsmBars = 444     // int
    static let serviceString = 448        // char[100]
    static let secondaryServiceString = 548 // char[100]
    static let serviceCrossfadeString = 648 // char[100]
    static let secondaryServiceCrossfadeString = 748 // char[100]
    static let wifiBars = 2088            // int
    static let dataNetworkType = 2096     // uint
    static let secondaryDataNetworkType = 2100 // uint
    static let batteryCapacity = 2104     // int
    static let batteryDetailString = 2112 // char[150]
    static let displayRawBits = 2532      // bit0=BluetoothConnected, bit1=GSMSignal, bit2=WifiSignal
    static let breadcrumbTitle = 2544     // char[256]
    static let personName = 3056          // char[100]
    static let primaryBadgeString = 3172  // char[100]
    static let secondaryBadgeString = 3272 // char[100]
}

/// override ビットの位置（ワード番号, ビット番号）
private enum SBOverrideBit {
    static let timeString = (0, 0)
    static let dateString = (0, 1)
    static let gsmBars = (0, 4)
    static let secondaryGsmBars = (0, 5)
    static let serviceString = (0, 6)
    static let secondaryServiceString = (0, 7)
    static let wifiBars = (0, 14)
    static let dataNetworkType = (0, 15)
    static let secondaryDataNetworkType = (0, 16)
    static let batteryCapacity = (0, 18)
    static let batteryDetailString = (0, 20)
    static let breadcrumb = (0, 26)
    static let displayRawGSM = (1, 0)
    static let displayRawWifi = (1, 1)
    static let personName = (1, 2)
    static let primaryBadge = (1, 5)
    static let secondaryBadge = (1, 6)
}

private struct SBItemSpec: Identifiable {
    let index: Int
    let name: String
    var id: Int { index }
}

// Gestalt+ 2.0.2: iOS 27+ では SpringBoard は旧 statusBarOverrides 構造体を読まず、
// StatusBarOverrides.archive (NSKeyedArchiver binary plist) を読む。
// そのため iOS 27+ では archive 形式の画面を出し、旧形式は iOS 26 以下専用にした。
// これが「VPNアイコン非表示などが反映されない」真因だった。

struct StatusBarEditorView: View {
    var body: some View {
        if #available(iOS 27.0, *) {
            ArchiveStatusBarEditorView()
        } else {
            LegacyStatusBarEditorView()
        }
    }
}

struct LegacyStatusBarEditorView: View {
    @EnvironmentObject private var mgr: ErosionManager

    private static let dirPath = "/private/var/mobile/Library/SpringBoard"
    private static let filePath = "/private/var/mobile/Library/SpringBoard/statusBarOverrides"
    private static var backupURL: URL {
        URL.documentsDirectory.appendingPathComponent("OriginalStatusBarOverrides.bin")
    }
    private static var backupSHAURL: URL {
        URL.documentsDirectory.appendingPathComponent("OriginalStatusBarOverrides.bin.sha256")
    }
    private static var preApplyURL: URL {
        URL.documentsDirectory.appendingPathComponent("PreApplyStatusBarOverrides.bin")
    }

    private static let itemSpecs: [SBItemSpec] = [
        SBItemSpec(index: 0, name: "時刻"),
        SBItemSpec(index: 1, name: "日付"),
        SBItemSpec(index: 2, name: "集中モード"),
        SBItemSpec(index: 3, name: "機内モード"),
        SBItemSpec(index: 4, name: "セルラー信号"),
        SBItemSpec(index: 5, name: "第2セルラー信号"),
        SBItemSpec(index: 6, name: "キャリア名"),
        SBItemSpec(index: 7, name: "第2キャリア名"),
        SBItemSpec(index: 9, name: "データ通信種別"),
        SBItemSpec(index: 10, name: "第2データ通信種別"),
        SBItemSpec(index: 12, name: "バッテリー"),
        SBItemSpec(index: 13, name: "バッテリー詳細"),
        SBItemSpec(index: 16, name: "Bluetooth"),
        SBItemSpec(index: 18, name: "アラーム"),
        SBItemSpec(index: 21, name: "位置情報"),
        SBItemSpec(index: 22, name: "画面回転ロック"),
        SBItemSpec(index: 23, name: "カメラ使用中"),
        SBItemSpec(index: 24, name: "AirPlay"),
        SBItemSpec(index: 26, name: "CarPlay"),
        SBItemSpec(index: 28, name: "マイク使用中"),
        SBItemSpec(index: 29, name: "VPN"),
        SBItemSpec(index: 41, name: "音声コントロール")
    ]

    @State private var isLoading = false
    @State private var isWritable = false
    @State private var statusNote = "読み込み中です"
    @State private var baseline = Data(count: SBLayout.totalSize)
    @State private var working = Data(count: SBLayout.totalSize)
    @State private var fileExists = false
    @State private var hasBackup = false
    @State private var diffLines: [String]? = nil
    @State private var logLines: [String] = []

    var body: some View {
        List {
            Section {
                HStack(spacing: 10) {
                    Image(systemName: isWritable ? "checkmark.shield.fill" : "lock.circle.fill")
                        .foregroundStyle(isWritable ? .green : .orange)
                        .font(.title3)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(isWritable ? "書き込み可能（差分確認つき）" : "書き込み不可")
                            .font(.subheadline.weight(.semibold))
                        Text(statusNote)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    if isLoading { ProgressView() }
                }
                .padding(.vertical, 2)
                if hasBackup {
                    Button(role: .destructive) { confirmRestoreBackup() } label: {
                        Label("初回バックアップへ復元", systemImage: "arrow.counterclockwise")
                    }
                    .disabled(!isWritable)
                }
                Button(role: .destructive) { confirmClearOverrides() } label: {
                    Label("上書きをすべて消して純正表示へ", systemImage: "eraser")
                }
                .disabled(!isWritable)
                Button {
                    UIPasteboard.general.string = fullLogText()
                    Haptic.shared.notify(.success)
                } label: {
                    Label("ログを全部コピー", systemImage: "doc.on.doc")
                }
            } header: {
                HeaderLabel("状態", symbol: "info.circle")
            } footer: {
                Text("反映には Respring が必要です。初回バックアップは上書きしません。書き込み前に変更前スナップショットを保存し、読回検証に失敗したら自動で戻します。")
            }

            Section {
                Toggle("VPN アイコンを非表示", isOn: Binding(
                    get: { itemOverrideValue(29, in: working) && !itemEnabledValue(29, in: working) },
                    set: { hide in
                        setItemOverride(29, hide, in: &working)
                        if hide { setItemEnabled(29, false, in: &working) }
                    }
                ))
                .disabled(!isWritable)
                overrideIntRow(title: "電波強度（Wi-Fi の本数）", bit: SBOverrideBit.wifiBars,
                               offset: SBLayout.wifiBars, range: 0...3)
                overrideIntRow(title: "電波強度（セルラーの本数）", bit: SBOverrideBit.gsmBars,
                               offset: SBLayout.gsmBars, range: 0...4)
                legacyNetworkTypeRow()
                rawSignalRow(title: "Wi-Fi 電波を数値（dBm）表示", bit: SBOverrideBit.displayRawWifi, rawBit: 2)
                rawSignalRow(title: "セルラー電波を数値（dBm）表示", bit: SBOverrideBit.displayRawGSM, rawBit: 1)
            } header: {
                HeaderLabel("クイック操作（VPN・電波）", symbol: "antenna.radiowaves.left.and.right")
            } footer: {
                Text("表示だけの上書きです。実際の接続や電波の強さは変わりません。通信表示（5G 等）は旧形式の dataNetworkType へ同じ番号で書きます。Wi-Fi モデルでの出し方：通信表示に加えてキャリア名とセルラー電波本数も上書きし、アイコン表示／非表示で「セルラー信号」「キャリア名」「データ通信種別」を表示強制にしてください。それでも出ない場合があります（実機未確認）。カスタム文字列は旧形式に対応項目がありません。反映には Respring が必要で、右上の「適用」から差分を確認して書き込みます。")
            }

            Section {
                overrideTextRow(title: "キャリア名", bit: SBOverrideBit.serviceString,
                                offset: SBLayout.serviceString, capacity: 100)
                overrideTextRow(title: "第2キャリア名", bit: SBOverrideBit.secondaryServiceString,
                                offset: SBLayout.secondaryServiceString, capacity: 100)
                overrideTextRow(title: "時刻の文字列", bit: SBOverrideBit.timeString,
                                offset: SBLayout.timeString, capacity: 64)
                overrideTextRow(title: "日付の文字列（iPad）", bit: SBOverrideBit.dateString,
                                offset: SBLayout.dateString, capacity: 256)
                overrideTextRow(title: "バッテリー詳細の文字列", bit: SBOverrideBit.batteryDetailString,
                                offset: SBLayout.batteryDetailString, capacity: 150)
                overrideTextRow(title: "戻る先の文字列（パンくず）", bit: SBOverrideBit.breadcrumb,
                                offset: SBLayout.breadcrumbTitle, capacity: 256)
                overrideTextRow(title: "人物名", bit: SBOverrideBit.personName,
                                offset: SBLayout.personName, capacity: 100)
                overrideTextRow(title: "第1バッジ文字列", bit: SBOverrideBit.primaryBadge,
                                offset: SBLayout.primaryBadgeString, capacity: 100)
                overrideTextRow(title: "第2バッジ文字列", bit: SBOverrideBit.secondaryBadge,
                                offset: SBLayout.secondaryBadgeString, capacity: 100)
            } header: {
                HeaderLabel("文字列の上書き", symbol: "textformat")
            }

            Section {
                overrideIntRow(title: "セルラー信号の本数", bit: SBOverrideBit.gsmBars,
                               offset: SBLayout.gsmBars, range: 0...4)
                overrideIntRow(title: "Wi-Fi 信号の本数", bit: SBOverrideBit.wifiBars,
                               offset: SBLayout.wifiBars, range: 0...3)
                overrideIntRow(title: "バッテリー容量（％）", bit: SBOverrideBit.batteryCapacity,
                               offset: SBLayout.batteryCapacity, range: 0...100)
                overrideIntRow(title: "データ通信種別", bit: SBOverrideBit.dataNetworkType,
                               offset: SBLayout.dataNetworkType, range: 0...12)
                rawSignalRow(title: "セルラー信号を数値表示", bit: SBOverrideBit.displayRawGSM, rawBit: 1)
                rawSignalRow(title: "Wi-Fi 信号を数値表示", bit: SBOverrideBit.displayRawWifi, rawBit: 2)
            } header: {
                HeaderLabel("数値の上書き", symbol: "number")
            } footer: {
                Text("データ通信種別はシステム内部の番号です。意味が分からない場合は変更しないでください。")
            }

            Section {
                ForEach(Self.itemSpecs) { spec in
                    itemRow(spec)
                }
            } header: {
                HeaderLabel("アイコンの表示／非表示", symbol: "eye")
            } footer: {
                Text("「上書き」を ON にした場合だけ、表示／非表示が強制されます。OFF の項目はシステムの判断に戻ります。")
            }
        }
        .navigationTitle("ステータスバー編集")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button {
                    Task { await loadState() }
                } label: {
                    Label("再読み込み", systemImage: "arrow.clockwise")
                }
                Button("適用") { prepareApply() }
                    .fontWeight(.semibold)
                    .disabled(!isWritable || isLoading || working == baseline)
            }
        }
        .sheet(item: Binding(
            get: { diffLines.map { DiffPayload(lines: $0) } },
            set: { diffLines = $0?.lines }
        )) { payload in
            NavigationStack {
                List(payload.lines, id: \.self) { line in
                    Text(line)
                        .font(.system(.caption, design: .monospaced))
                }
                .navigationTitle("変更の差分プレビュー")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("キャンセル") { diffLines = nil }
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("確認して書き込む") {
                            diffLines = nil
                            commit()
                        }
                        .fontWeight(.semibold)
                    }
                }
            }
        }
        .onAppear {
            if !isLoading { Task { await loadState() } }
        }
    }

    private struct DiffPayload: Identifiable {
        let lines: [String]
        var id: String { lines.joined(separator: "\n") }
    }

    // MARK: - 行

    @ViewBuilder
    private func overrideTextRow(title: String, bit: (Int, Int), offset: Int, capacity: Int) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Toggle(title, isOn: overrideBitBinding(bit))
            if overrideBitValue(bit, in: working) {
                TextField(title, text: textBinding(offset: offset, capacity: capacity))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            }
        }
        .disabled(!isWritable)
    }

    @ViewBuilder
    private func overrideIntRow(title: String, bit: (Int, Int), offset: Int, range: ClosedRange<Int>) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Toggle(title, isOn: overrideBitBinding(bit))
            if overrideBitValue(bit, in: working) {
                Stepper(value: intBinding(offset: offset, range: range), in: range) {
                    Text("\(title)：\(intValue(offset: offset, in: working))")
                }
            }
        }
        .disabled(!isWritable)
    }

    /// 通信表示（5G 等）ピッカー（旧形式 dataNetworkType、archive と同じ番号）。
    @ViewBuilder
    private func legacyNetworkTypeRow() -> some View {
        Picker("通信表示（5G 等）", selection: Binding(
            get: {
                overrideBitValue(SBOverrideBit.dataNetworkType, in: working)
                    ? intValue(offset: SBLayout.dataNetworkType, in: working) : -1
            },
            set: { value in
                if value < 0 {
                    setOverrideBit(SBOverrideBit.dataNetworkType, false, in: &working)
                } else if value == 98 {
                    // 圏外: 種別なし＋キャリア名「圏外」＋電波0本
                    setOverrideBit(SBOverrideBit.dataNetworkType, true, in: &working)
                    setIntValue(0, offset: SBLayout.dataNetworkType, in: &working)
                    setOverrideBit(SBOverrideBit.serviceString, true, in: &working)
                    setTextValue("圏外", offset: SBLayout.serviceString, capacity: 100, in: &working)
                    setOverrideBit(SBOverrideBit.gsmBars, true, in: &working)
                    setIntValue(0, offset: SBLayout.gsmBars, in: &working)
                } else {
                    setOverrideBit(SBOverrideBit.dataNetworkType, true, in: &working)
                    setIntValue(value, offset: SBLayout.dataNetworkType, in: &working)
                }
            }
        )) {
            Text("変更なし").tag(-1)
            Text("5G").tag(10)
            Text("5G+").tag(11)
            Text("5GA").tag(15)
            Text("5G UW").tag(12)
            Text("5G UC").tag(13)
            Text("5GE").tag(7)
            Text("LTE").tag(6)
            Text("LTE-A").tag(8)
            Text("LTE+").tag(9)
            Text("4G").tag(5)
            Text("3G").tag(4)
            Text("EDGE").tag(3)
            Text("GPRS").tag(2)
            Text("1x").tag(1)
            Text("衛星").tag(14)
            Text("なし").tag(0)
            Text("圏外").tag(98)
        }
        .disabled(!isWritable)
    }

    @ViewBuilder
    private func rawSignalRow(title: String, bit: (Int, Int), rawBit: Int) -> some View {
        Toggle(title, isOn: Binding(
            get: { overrideBitValue(bit, in: working) && rawDisplayValue(rawBit, in: working) },
            set: { enabled in
                setOverrideBit(bit, enabled, in: &working)
                setRawDisplayValue(rawBit, enabled, in: &working)
            }
        ))
        .disabled(!isWritable)
    }

    @ViewBuilder
    private func itemRow(_ spec: SBItemSpec) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(spec.name)
                Text(itemOverrideValue(spec.index, in: working) ? "上書き中" : "システム判断")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Toggle("上書き", isOn: Binding(
                get: { itemOverrideValue(spec.index, in: working) },
                set: { setItemOverride(spec.index, $0, in: &working) }
            ))
            .labelsHidden()
            Toggle("表示", isOn: Binding(
                get: { itemEnabledValue(spec.index, in: working) },
                set: { setItemEnabled(spec.index, $0, in: &working) }
            ))
            .labelsHidden()
            .disabled(!itemOverrideValue(spec.index, in: working))
            Text("表示")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .disabled(!isWritable)
    }

    // MARK: - バイト操作

    private func overrideBitValue(_ bit: (Int, Int), in data: Data) -> Bool {
        let wordOffset = bit.0 == 0 ? SBLayout.overrideBitsWord0 : SBLayout.overrideBitsWord1
        guard data.count >= wordOffset + 4 else { return false }
        let word = data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: wordOffset, as: UInt32.self) }
        return (word >> UInt32(bit.1)) & 1 == 1
    }

    private func setOverrideBit(_ bit: (Int, Int), _ enabled: Bool, in data: inout Data) {
        let wordOffset = bit.0 == 0 ? SBLayout.overrideBitsWord0 : SBLayout.overrideBitsWord1
        guard data.count >= wordOffset + 4 else { return }
        var word = data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: wordOffset, as: UInt32.self) }
        if enabled {
            word |= (1 << UInt32(bit.1))
        } else {
            word &= ~(1 << UInt32(bit.1))
        }
        withUnsafeBytes(of: word) { bytes in
            data.replaceSubrange(wordOffset..<(wordOffset + 4), with: bytes)
        }
    }

    private func overrideBitBinding(_ bit: (Int, Int)) -> Binding<Bool> {
        Binding(
            get: { overrideBitValue(bit, in: working) },
            set: { setOverrideBit(bit, $0, in: &working) }
        )
    }

    private func textValue(offset: Int, capacity: Int, in data: Data) -> String {
        let start = SBLayout.valuesOffset + offset
        guard data.count >= start + capacity else { return "" }
        let slice = data[start..<(start + capacity)]
        let end = slice.firstIndex(of: 0) ?? slice.endIndex
        return String(bytes: slice[slice.startIndex..<end], encoding: .utf8) ?? ""
    }

    private func setTextValue(_ text: String, offset: Int, capacity: Int, in data: inout Data) {
        let start = SBLayout.valuesOffset + offset
        guard data.count >= start + capacity else { return }
        var bytes = [UInt8](repeating: 0, count: capacity)
        let utf8 = Array(text.utf8.prefix(capacity - 1))
        bytes.replaceSubrange(0..<utf8.count, with: utf8)
        data.replaceSubrange(start..<(start + capacity), with: bytes)
    }

    private func textBinding(offset: Int, capacity: Int) -> Binding<String> {
        Binding(
            get: { textValue(offset: offset, capacity: capacity, in: working) },
            set: { setTextValue($0, offset: offset, capacity: capacity, in: &working) }
        )
    }

    private func intValue(offset: Int, in data: Data) -> Int {
        let start = SBLayout.valuesOffset + offset
        guard data.count >= start + 4 else { return 0 }
        return Int(data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: start, as: Int32.self) })
    }

    private func setIntValue(_ value: Int, offset: Int, in data: inout Data) {
        let start = SBLayout.valuesOffset + offset
        guard data.count >= start + 4 else { return }
        let v = Int32(value)
        withUnsafeBytes(of: v) { bytes in
            data.replaceSubrange(start..<(start + 4), with: bytes)
        }
    }

    private func intBinding(offset: Int, range: ClosedRange<Int>) -> Binding<Int> {
        Binding(
            get: { min(max(intValue(offset: offset, in: working), range.lowerBound), range.upperBound) },
            set: { setIntValue(min(max($0, range.lowerBound), range.upperBound), offset: offset, in: &working) }
        )
    }

    private func rawDisplayValue(_ rawBit: Int, in data: Data) -> Bool {
        let start = SBLayout.valuesOffset + SBLayout.displayRawBits
        guard data.count >= start + 4 else { return false }
        let word = data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: start, as: UInt32.self) }
        return (word >> UInt32(rawBit)) & 1 == 1
    }

    private func setRawDisplayValue(_ rawBit: Int, _ enabled: Bool, in data: inout Data) {
        let start = SBLayout.valuesOffset + SBLayout.displayRawBits
        guard data.count >= start + 4 else { return }
        var word = data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: start, as: UInt32.self) }
        if enabled {
            word |= (1 << UInt32(rawBit))
        } else {
            word &= ~(1 << UInt32(rawBit))
        }
        withUnsafeBytes(of: word) { bytes in
            data.replaceSubrange(start..<(start + 4), with: bytes)
        }
    }

    private func itemOverrideValue(_ index: Int, in data: Data) -> Bool {
        guard index < 46, data.count > index else { return false }
        return data[index] != 0
    }

    private func setItemOverride(_ index: Int, _ enabled: Bool, in data: inout Data) {
        guard index < 46, data.count > index else { return }
        data[index] = enabled ? 1 : 0
    }

    private func itemEnabledValue(_ index: Int, in data: Data) -> Bool {
        let start = SBLayout.valuesOffset + SBLayout.itemIsEnabled + index
        guard index < 46, data.count > start else { return false }
        return data[start] != 0
    }

    private func setItemEnabled(_ index: Int, _ enabled: Bool, in data: inout Data) {
        let start = SBLayout.valuesOffset + SBLayout.itemIsEnabled + index
        guard index < 46, data.count > start else { return }
        data[start] = enabled ? 1 : 0
    }

    // MARK: - 読み込み・書き込み

    private func appendLog(_ line: String) {
        logLines.append(line)
        if logLines.count > 200 { logLines.removeFirst(logLines.count - 200) }
    }

    /// セルラー完全偽装・強めの現在値（実機 MobileGestalt の CacheExtra）。
    /// 5G+ ログ1回で「強め適用済みか」を切り分けるため（2.2.3）。
    private func cellularStrongDiagnosticLines() -> [String] {
        guard let live = PendingApply.liveDict(),
              let extra = live["CacheExtra"] as? NSDictionary else {
            return ["セルラー強め: 実機 MobileGestalt を読めませんでした"]
        }
        func flag(_ key: String) -> String {
            (extra[key] as? NSNumber).map { $0.boolValue ? "true" : "false" } ?? "なし"
        }
        let telephony = flag(MGKey.telephony)
        let cellularData = flag(MGKey.cellularDataCapability)
        let hasBaseband = flag(MGKey.hasBaseband)
        let productType = extra[MGKey.prodType] as? String ?? "なし"
        let strongOn = telephony == "true" && cellularData == "true"
        return [
            "セルラー強め: \(strongOn ? "ON（適用済み）" : "OFF／未適用")",
            "TelephonyCapability: CacheExtra=\(telephony)",
            "CellularDataCapability: CacheExtra=\(cellularData)",
            "HasBaseband: CacheExtra=\(hasBaseband)",
            "ProductType: CacheExtra=\(productType)",
        ]
    }

    private var cellularStrongStatusLine: String {
        let lines = cellularStrongDiagnosticLines()
        if lines.first?.contains("ON") == true {
            return "セルラー強め：適用済みです。「モバイル通信」項目が出ている状態で通信表示を試してください。"
        }
        return "セルラー強め：未適用です。先に Gestalt タブ→危険項目を解錠→セルラー完全偽装・強め ON→適用→冷再起動すると、通信表示の枠が出る可能性があります。"
    }

    private func fullLogText() -> String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "?"
        var lines = [
            "Gestalt+ \(version) (build \(build)) ステータスバー編集ログ",
            "対象: \(Self.filePath)",
            "ファイル存在: \(fileExists) / 書き込み可能: \(isWritable) / 初回バックアップ: \(hasBackup)",
            "状態: \(statusNote)"
        ]
        lines.append(contentsOf: logLines)
        return lines.joined(separator: "\n")
    }

    private func loadState() async {
        isLoading = true
        defer { isLoading = false }
        appendLog("読み込み開始")

        let dirGrant = await wq.grantAccessAsync(path: Self.dirPath, requireWrite: true)
        var lastGrant = dirGrant
        if fm.fileExists(atPath: Self.filePath), !fm.isWritableFile(atPath: Self.filePath) {
            lastGrant = await wq.grantAccessAsync(path: Self.filePath, requireWrite: true)
        }

        appendLog("フォルダ認可: \(dirGrant.0) \(dirGrant.1)")
        fileExists = fm.fileExists(atPath: Self.filePath)
        appendLog("対象ファイル存在: \(fileExists)")
        let dirWritable = fm.isWritableFile(atPath: Self.dirPath)
        let fileWritable = !fileExists || fm.isWritableFile(atPath: Self.filePath)
        isWritable = dirWritable && fileWritable

        var current = Data(count: SBLayout.totalSize)
        if fileExists {
            guard let data = try? Data(contentsOf: URL(fileURLWithPath: Self.filePath)) else {
                statusNote = "statusBarOverrides を読み込めませんでした（認可の戻り値：\(lastGrant.1)）"
                isWritable = false
                return
            }
            if data.count == SBLayout.totalSize {
                current = data
            } else if data.count > SBLayout.totalSize {
                current = data.prefix(SBLayout.totalSize)
                statusNote = "既存ファイルが想定より大きいため、先頭 \(SBLayout.totalSize) バイトだけを編集対象にします"
            } else {
                // 想定より小さいファイルは壊れている可能性があるため、上書き対象にしない。
                statusNote = "利用不可：既存ファイルの大きさが想定（\(SBLayout.totalSize) バイト）と異なるため、安全のため編集を止めています"
                isWritable = false
                baseline = current
                working = current
                return
            }
            // 初回バックアップは上書きしない。
            if !fm.fileExists(atPath: Self.backupURL.path) {
                let sha = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
                try? data.write(to: Self.backupURL, options: .atomic)
                mgExcludeFromCloudBackup(Self.backupURL)
                try? Data(sha.utf8).write(to: Self.backupSHAURL, options: .atomic)
                mgExcludeFromCloudBackup(Self.backupSHAURL)
            }
        }
        hasBackup = fm.fileExists(atPath: Self.backupURL.path)
        baseline = current
        working = current
        if isWritable {
            statusNote = fileExists
                ? "既存の上書き設定を読み込みました\(hasBackup ? "・初回バックアップ保存済み" : "")"
                : "上書きファイルはまだありません。適用すると新規作成します"
        } else {
            statusNote = "利用不可：SpringBoard フォルダへ書き込めません（認可の戻り値：\(lastGrant.1)）。署名の App Group を確認してください"
        }
    }

    private func describe(_ data: Data) -> [String] {
        var lines: [String] = []
        func text(_ title: String, _ bit: (Int, Int), _ offset: Int, _ capacity: Int) {
            lines.append("\(title)：\(overrideBitValue(bit, in: data) ? "「\(textValue(offset: offset, capacity: capacity, in: data))」" : "上書きなし")")
        }
        func num(_ title: String, _ bit: (Int, Int), _ offset: Int) {
            lines.append("\(title)：\(overrideBitValue(bit, in: data) ? "\(intValue(offset: offset, in: data))" : "上書きなし")")
        }
        text("キャリア名", SBOverrideBit.serviceString, SBLayout.serviceString, 100)
        text("第2キャリア名", SBOverrideBit.secondaryServiceString, SBLayout.secondaryServiceString, 100)
        text("時刻", SBOverrideBit.timeString, SBLayout.timeString, 64)
        text("日付", SBOverrideBit.dateString, SBLayout.dateString, 256)
        text("バッテリー詳細", SBOverrideBit.batteryDetailString, SBLayout.batteryDetailString, 150)
        text("パンくず", SBOverrideBit.breadcrumb, SBLayout.breadcrumbTitle, 256)
        num("セルラー信号", SBOverrideBit.gsmBars, SBLayout.gsmBars)
        lines.append("通信表示：\(overrideBitValue(SBOverrideBit.dataNetworkType, in: data) ? StatusBarArchive.networkLabel(forType: intValue(offset: SBLayout.dataNetworkType, in: data)) : "上書きなし")")
        num("Wi-Fi 信号", SBOverrideBit.wifiBars, SBLayout.wifiBars)
        num("バッテリー容量", SBOverrideBit.batteryCapacity, SBLayout.batteryCapacity)
        for spec in Self.itemSpecs where itemOverrideValue(spec.index, in: data) {
            lines.append("アイコン「\(spec.name)」：\(itemEnabledValue(spec.index, in: data) ? "表示を強制" : "非表示を強制")")
        }
        return lines
    }

    private func prepareApply() {
        let before = describe(baseline)
        let after = describe(working)
        var lines: [String] = []
        for (b, a) in zip(before, after) where b != a {
            lines.append("変更前 \(b)")
            lines.append("変更後 \(a)")
        }
        if lines.isEmpty {
            // 文字列以外のバイトだけが変わった場合も、差分として明示する。
            let changed = zip(baseline, working).filter { $0 != $1 }.count
            lines = ["バイト単位で \(changed) か所が変わります"]
        }
        diffLines = lines
    }

    private func commit() {
        writeAndVerify(working, successTitle: "ステータスバーの上書きを書き込みました")
    }

    private func writeAndVerify(_ data: Data, successTitle: String) {
        Task { await writeAndVerifyAsync(data, successTitle: successTitle) }
    }

    private func writeAndVerifyAsync(_ data: Data, successTitle: String) async {
        let targetURL = URL(fileURLWithPath: Self.filePath)
        // 書き込み直前に認可を取り直す（画面を開いてから時間が経つと失効し得るため）。
        let dirGrant = await wq.grantAccessAsync(path: Self.dirPath, requireWrite: true)
        appendLog("書き込み前フォルダ認可: \(dirGrant.0) code=\(dirGrant.1) \(dirGrant.2)")
        let existedBefore = fm.fileExists(atPath: Self.filePath)
        if existedBefore, !fm.isWritableFile(atPath: Self.filePath) {
            let fileGrant = await wq.grantAccessAsync(path: Self.filePath, requireWrite: true)
            appendLog("書き込み前ファイル認可: \(fileGrant.0) code=\(fileGrant.1) \(fileGrant.2)")
        }
        appendLog("書き込み開始: 既存ファイル=\(existedBefore) サイズ=\(data.count)")

        let previous = try? Data(contentsOf: targetURL)
        if let previous {
            try? previous.write(to: Self.preApplyURL, options: .atomic)
            mgExcludeFromCloudBackup(Self.preApplyURL)
            // 初回バックアップがまだ無ければ、現在の対象ファイルからその場で作る。
            if !fm.fileExists(atPath: Self.backupURL.path) {
                let sha = SHA256.hash(data: previous).map { String(format: "%02x", $0) }.joined()
                try? previous.write(to: Self.backupURL, options: .atomic)
                mgExcludeFromCloudBackup(Self.backupURL)
                try? Data(sha.utf8).write(to: Self.backupSHAURL, options: .atomic)
                mgExcludeFromCloudBackup(Self.backupSHAURL)
                hasBackup = fm.fileExists(atPath: Self.backupURL.path)
                appendLog("初回バックアップを作成: \(hasBackup)")
            }
        } else {
            appendLog("対象ファイルが無いため新規作成経路で書き込みます")
        }

        // 初回は statusBarOverrides 自体が存在しないため createIfMissing が必須。
        let res = writeFileAtomically(data, to: targetURL, createIfMissing: true)
        appendLog("書き込み結果: \(res.0) \(res.1)")
        guard res.0 else {
            Alertinator.shared.alert(
                title: "書き込みに失敗しました",
                body: res.1 + "\n\n失敗した段階とエラーコードは上記のとおりです。「ログを全部コピー」で詳細をコピーして送ってください。",
                actionLabel: "ログを全部コピー",
                action: { UIPasteboard.general.string = fullLogText() }
            )
            return
        }
        let readback = try? Data(contentsOf: targetURL)
        guard readback == data else {
            appendLog("読回検証失敗: 読み戻しサイズ=\(readback?.count ?? -1)")
            // 読回検証に失敗したら変更前へ自動ロールバックする。
            if let previous {
                _ = writeFileAtomically(previous, to: targetURL, createIfMissing: true)
            } else {
                // 新規作成だった場合は、作ったファイルを消して元の状態へ戻す。
                try? fm.removeItem(at: targetURL)
            }
            Alertinator.shared.alert(
                title: "読回検証に失敗したため戻しました",
                body: "【段階：読回検証】書き込んだ内容と読み戻した内容が一致しなかったため、変更前の状態へ自動ロールバックしました。「ログを全部コピー」で詳細をコピーできます。",
                actionLabel: "ログを全部コピー",
                action: { UIPasteboard.general.string = fullLogText() }
            )
            await loadState()
            return
        }
        appendLog("書き込み＋読回検証 成功")
        baseline = data
        working = data
        fileExists = true
        Haptic.shared.notify(.success)
        Alertinator.shared.alert(
            title: successTitle,
            body: "反映には Respring が必要です。",
            actionLabel: "今すぐ Respring",
            action: { mgr.shouldRespring = true }
        )
    }

    private func confirmClearOverrides() {
        Alertinator.shared.alert(
            title: "上書きをすべて消しますか？",
            body: "statusBarOverrides を空の上書き状態へ戻し、純正表示にします。初回バックアップは残ります。",
            actionLabel: "消して純正表示へ",
            action: {
                writeAndVerify(Data(count: SBLayout.totalSize), successTitle: "上書きを消しました")
            }
        )
    }

    private func confirmRestoreBackup() {
        guard let bakData = try? Data(contentsOf: Self.backupURL), bakData.count == SBLayout.totalSize else {
            Alertinator.shared.alert(title: "バックアップを読み込めません", body: "初回バックアップが見つからないか、大きさが想定と異なります。")
            return
        }
        if let shaData = try? Data(contentsOf: Self.backupSHAURL),
           let savedHex = String(data: shaData, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
           savedHex.count == 64 {
            let actualHex = SHA256.hash(data: bakData).map { String(format: "%02x", $0) }.joined()
            guard actualHex.caseInsensitiveCompare(savedHex) == .orderedSame else {
                Alertinator.shared.alert(title: "バックアップの検証に失敗しました", body: "SHA-256 が一致しないため、復元を中止しました。")
                return
            }
        }
        Alertinator.shared.alert(
            title: "初回バックアップへ復元しますか？",
            body: "初めてこの画面を開いた時点の状態へ戻します。",
            actionLabel: "復元する",
            action: {
                writeAndVerify(bakData, successTitle: "初回バックアップへ復元しました")
            }
        )
    }
}


// MARK: - iOS 27+ archive 形式

/// iOS 27+ の StatusBarOverrides.archive を編集する画面。
/// 旧構造体形式（iOS 26 以下）は LegacyStatusBarEditorView が担当する。
struct ArchiveStatusBarEditorView: View {
    @EnvironmentObject private var mgr: ErosionManager

    private static let dirPath = "/private/var/mobile/Library/SpringBoard"
    private static let filePath = StatusBarArchive.path
    private static var backupURL: URL {
        URL.documentsDirectory.appendingPathComponent("OriginalStatusBarOverrides.archive")
    }
    private static var noOriginalMarkerURL: URL {
        URL.documentsDirectory.appendingPathComponent("OriginalStatusBarOverrides.none")
    }
    private static var preApplyURL: URL {
        URL.documentsDirectory.appendingPathComponent("PreApplyStatusBarOverrides.archive")
    }
    private static var configURL: URL {
        URL.documentsDirectory.appendingPathComponent("StatusBarArchiveConfig.json")
    }

    @State private var config = SBArchiveConfig()
    @State private var isLoading = false
    @State private var isWritable = false
    @State private var fileExists = false
    @State private var statusNote = "読み込み中です"
    @State private var diagnosticLines: [String] = []
    @State private var logLines: [String] = []

    var body: some View {
        List {
            Section {
                HStack(spacing: 10) {
                    Image(systemName: isWritable ? "checkmark.shield.fill" : "lock.circle.fill")
                        .foregroundStyle(isWritable ? .green : .orange)
                        .font(.title3)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(isWritable ? "書き込み可能（iOS 27 archive 形式）" : "書き込み不可")
                            .font(.subheadline.weight(.semibold))
                        Text(statusNote)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    if isLoading { ProgressView() }
                }
                .padding(.vertical, 2)
                Button(role: .destructive) { confirmRestore() } label: {
                    Label("上書きを消して純正表示へ（要・再起動）", systemImage: "eraser")
                }
                .disabled(!isWritable || !fileExists)
                Button {
                    UIPasteboard.general.string = fullLogText()
                    Haptic.shared.notify(.success)
                } label: {
                    Label("ログを全部コピー", systemImage: "doc.on.doc")
                }
            } header: {
                HeaderLabel("状態", symbol: "info.circle")
            } footer: {
                Text("iOS 27 以降、SpringBoard は旧 statusBarOverrides 構造体を読まず StatusBarOverrides.archive を読みます。2.0.1 以前は旧形式に書いていたため反映されませんでした。適用後は Respring で反映します。純正へ戻すときは archive を削除して再起動してください（Respring だけだと SpringBoard が書き戻す場合があります）。")
            }

            Section {
                Toggle("VPN アイコンを非表示", isOn: $config.hideVPN)
                Toggle("位置情報アイコンを非表示", isOn: $config.hideLocation)
                Toggle("画面回転ロックを非表示", isOn: $config.hideRotationLock)
                Toggle("アラームを非表示", isOn: $config.hideAlarm)
                Toggle("消音ベルを非表示", isOn: $config.hideRingerSilence)
                Toggle("集中モードを非表示", isOn: $config.hideQuietMode)
                Toggle("Bluetooth を非表示", isOn: $config.hideBluetooth)
            } header: {
                HeaderLabel("アイコンの非表示", symbol: "eye.slash")
            }
            .disabled(!isWritable)

            Section {
                Toggle("マイクのオレンジ点を非表示（実験）", isOn: $config.hideMicrophone)
                Toggle("カメラの緑点を非表示（実験）", isOn: $config.hideCamera)
                Toggle("画面収録の赤い表示を非表示（実験）", isOn: $config.hideScreenRecording)
            } header: {
                HeaderLabel("プライバシーインジケーター（実験）", symbol: "record.circle")
            } footer: {
                Text("正直な見立て：公開実装のステータスバー項目一覧にマイク／カメラ／画面収録の entry は無く、点は SpringBoard のセンサー活動表示（SBSensorActivityDataProvider 等）が別経路で描くため、OS が意図的に消せなくしている可能性が高く、効かない見込みです。候補 entry 名（microphoneEntry 等）で無効化を書く実験として実装しています。試し方：ON→適用→Respring→ボイスメモ録音／カメラ起動／画面収録開始で点が出るか確認。出たままなら「ログを全部コピー」を送ってください（診断に書いた entry が残ります）。")
            }
            .disabled(!isWritable)

            Section {
                toggleText("キャリア名", isOn: $config.carrierOn, text: $config.carrier)
                toggleText("キャリアのバッジ", isOn: $config.carrierBadgeOn, text: $config.carrierBadge)
                toggleStepper("セルラー信号の本数", isOn: $config.gsmOn, value: $config.gsmBars, range: 0...4)
                toggleText("第2キャリア名", isOn: $config.secondaryCarrierOn, text: $config.secondaryCarrier)
                toggleStepper("第2セルラー信号の本数", isOn: $config.secondaryGsmOn, value: $config.secondaryGsmBars, range: 0...4)
                toggleStepper("Wi-Fi 信号の本数", isOn: $config.wifiOn, value: $config.wifiBars, range: 0...3)
                Picker("通信表示（5G 等）", selection: Binding(
                    get: { config.networkTypeEnabled ? config.cellularType : -1 },
                    set: { value in
                        if value < 0 {
                            config.networkTypeOn = false
                        } else {
                            config.networkTypeOn = true
                            config.cellularType = value
                        }
                    }
                )) {
                    Text("変更なし").tag(-1)
                    Text("5G").tag(10)
                    Text("5G+").tag(11)
                    Text("5GA").tag(15)
                    Text("5G UW").tag(12)
                    Text("5G UC").tag(13)
                    Text("5GE").tag(7)
                    Text("LTE").tag(6)
                    Text("LTE-A").tag(8)
                    Text("LTE+").tag(9)
                    Text("4G").tag(5)
                    Text("3G").tag(4)
                    Text("EDGE").tag(3)
                    Text("GPRS").tag(2)
                    Text("1x").tag(1)
                    Text("衛星").tag(14)
                    Text("なし").tag(0)
                    Text("圏外").tag(98)
                    Text("カスタム文字列（実験）").tag(99)
                }
                if config.networkTypeEnabled {
                    Picker("表示方式", selection: Binding(
                        get: { config.networkMode },
                        set: { config.networkDisplayMode = $0 }
                    )) {
                        Text("キャリア名併記（iPad向け・推奨）").tag(1)
                        Text("全部入り（第2キャリア・バッジにも併記）").tag(2)
                        Text("全部入り＋Wi-Fi非表示＋パンくず併記").tag(3)
                        Text("標準（typeのみ）").tag(0)
                    }
                }
                if config.networkTypeEnabled && config.cellularType == 99 {
                    TextField("カスタム文字列", text: Binding(
                        get: { config.networkCustomText ?? "" },
                        set: { config.networkCustomText = $0 }
                    ))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                }
                Text(cellularStrongStatusLine)
                    .font(.caption)
                    .foregroundStyle(.orange)
                Button {
                    // 組み合わせプリセット（2.2.3）: セルラー強め適用済みを
                    // 前提に、5G+ 全部入り＋キャリア名明示＋電波4本を用意する。
                    config.networkTypeOn = true
                    config.cellularType = 11
                    config.networkDisplayMode = 2
                    config.carrierOn = true
                    if config.carrier.isEmpty { config.carrier = "5G+" }
                    config.gsmOn = true
                    config.gsmBars = 4
                    config.secondaryCarrierOn = true
                    if config.secondaryCarrier.isEmpty { config.secondaryCarrier = "5G+" }
                    config.secondaryGsmOn = true
                    config.secondaryGsmBars = 4
                } label: {
                    Label("組み合わせプリセット：セルラー強め＋5G+全部入り", systemImage: "antenna.radiowaves.left.and.right")
                }
                Text("プリセットはステータスバー側の設定を用意するだけです。先に Gestalt タブでセルラー完全偽装・強めを適用して冷再起動し、「モバイル通信」項目が出ている状態で、ホームから一括適用（またはこの画面の適用）→Respring してください。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } header: {
                HeaderLabel("電波・キャリア", symbol: "antenna.radiowaves.left.and.right")
            } footer: {
                Text("表示だけの上書きです。実際の接続や電波の強さは変わりません。実機結果（2026-12-31）：セルラー完全偽装・強めを適用すると「モバイル通信」項目とセルラー電波アイコンは出ますが、「5G+」の文字はまだ出ていません。公開研究では、電波・通信種別の実状態は上流の STTelephonyStatusDomainDataProvider（CommCenter 側）が持ち、archive 上書きは下流の whole-object 置換とされています。セルラー強めで Telephony 系が有効化された今、上流が「圏外／SIM なし」状態で type を上書きしているか、iPad の配置に通信種別文字の枠自体が無い可能性があります。試す順番：①セルラー強め適用済み（Gestalt タブ→危険項目解錠→強め ON→適用→冷再起動）を確認 ②通信表示「5G+」＋表示方式「キャリア名併記」→適用→Respring ③「全部入り」で再適用 ④「全部入り＋Wi-Fi非表示＋パンくず併記」で再適用（Wi-Fi アイコン表示中に通信種別枠が抑えられていないかの切り分け） ⑤キャリア名を明示設定（例「5G+」）＋全部入り。それでも出なければ「ログを全部コピー」を送ってください（セルラー強めの ON/OFF と cellularEntry 全フィールドが残ります）。下の組み合わせプリセットで②〜④の土台を1タップで用意できます。")
            }
            .disabled(!isWritable)

            Section {
                toggleText("時刻の文字列", isOn: $config.timeOn, text: $config.time)
                toggleStepper("バッテリー容量（％）", isOn: $config.batteryOn, value: $config.battery, range: 0...100)
                toggleText("戻る先の文字列（パンくず）", isOn: $config.breadcrumbOn, text: $config.breadcrumb)
            } header: {
                HeaderLabel("時刻・バッテリー", symbol: "clock")
            } footer: {
                Text("日付文字列・バッテリー詳細・dBm 数値表示は iOS 27 の archive 形式に対応項目がないため、この画面では扱いません（dBm は全体設定の SBShowRSSI を使ってください）。")
            }
            .disabled(!isWritable)

            Section {
                if diagnosticLines.isEmpty {
                    Text("まだ読み取れていません。再読み込みしてください。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(diagnosticLines, id: \.self) { line in
                        Text(line)
                            .font(.system(.caption, design: .monospaced))
                    }
                }
            } header: {
                HeaderLabel("診断（実際に書かれている内容）", symbol: "stethoscope")
            } footer: {
                Text("対象ファイルを読回して、入っている項目と値をそのまま表示します。反映されないときは「ログを全部コピー」を送ってください。")
            }
        }
        .navigationTitle("ステータスバー編集")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: config) { _, newConfig in
            // 一括適用（2.2.0）: 変更を未適用として溜める
            PendingApply.saveStatusBarPending(newConfig)
        }
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button {
                    Task { await loadState() }
                } label: {
                    Label("再読み込み", systemImage: "arrow.clockwise")
                }
                Button("適用") { Task { await apply() } }
                    .fontWeight(.semibold)
                    .disabled(!isWritable || isLoading || !config.hasAnyOverride)
            }
        }
        .onAppear {
            if !isLoading { Task { await loadState() } }
        }
    }

    @ViewBuilder
    private func toggleText(_ title: String, isOn: Binding<Bool>, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Toggle(title, isOn: isOn)
            if isOn.wrappedValue {
                TextField(title, text: text)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            }
        }
    }

    @ViewBuilder
    private func toggleStepper(_ title: String, isOn: Binding<Bool>, value: Binding<Int>, range: ClosedRange<Int>) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Toggle(title, isOn: isOn)
            if isOn.wrappedValue {
                Stepper(value: value, in: range) {
                    Text("\(title)：\(value.wrappedValue)")
                }
            }
        }
    }

    // MARK: - ログ・診断

    private func appendLog(_ line: String) {
        logLines.append(line)
        if logLines.count > 200 { logLines.removeFirst(logLines.count - 200) }
    }

    private func fullLogText() -> String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "?"
        var lines = [
            "Gestalt+ \(version) (build \(build)) ステータスバー編集ログ（iOS 27 archive 形式）",
            "対象: \(Self.filePath)",
            "ファイル存在: \(fileExists) / 書き込み可能: \(isWritable)",
            "状態: \(statusNote)",
            "設定: 通信表示=\(config.networkTypeEnabled ? StatusBarArchive.networkLabel(forType: config.cellularType) : "変更なし") type=\(config.cellularType) 表示方式=\(config.networkMode)（0=標準 1=キャリア名併記 2=全部入り 3=全部入り＋Wi-Fi非表示＋パンくず併記） キャリア名=\(config.carrierOn ? config.carrier : "未設定") 電波=\(config.gsmOn ? "\(config.gsmBars)本" : "未設定")",
        ]
        lines.append(contentsOf: cellularStrongDiagnosticLines())
        lines.append("--- 診断（読回内容・cellularEntry 全フィールド含む）---")
        lines.append(contentsOf: diagnosticLines)
        lines.append("--- 操作ログ ---")
        lines.append(contentsOf: logLines)
        return lines.joined(separator: "\n")
    }

    /// archive を $objects グラフとして読み、構造全体と
    /// STStatusBarData の項目・値を文字列化する（2.2.2）。
    /// 旧実装は PropertyListSerialization の UID 表現を辞書と誤認して
    /// 全参照解決に失敗し、常に「見つかりません」になっていた。
    private func describeArchive(_ data: Data) -> [String] {
        guard let graph = StatusBarArchive.parseGraph(data) else {
            return ["archive を読めません（\(data.count) バイト、bplist として解析失敗）"]
        }
        var lines = ["archive サイズ: \(data.count) バイト / $objects: \(graph.objects.count) 件"]
        lines.append("$top のキー: \(graph.top.map { $0.0 }.joined(separator: ", "))")
        if let root = graph.root {
            let rootClass = graph.className(of: root) ?? "?"
            let rootKeys = (root.pairs ?? []).map { $0.0 }.sorted().joined(separator: ", ")
            lines.append("root [\(rootClass)] のキー: \(rootKeys)")
        } else {
            lines.append("root が解決できません")
        }
        let classes = graph.classDefinitions.map { "[\($0.0)]\($0.1)" }.joined(separator: ", ")
        lines.append("クラス定義一覧: \(classes.isEmpty ? "なし" : classes)")
        guard let bar = graph.statusBarData else {
            lines.append("STStatusBarData が見つかりません（上記クラス一覧が実構造です）")
            return lines
        }
        let keys = (bar.pairs ?? []).map { $0.0 }.filter { $0 != "$class" }.sorted()
        if keys.isEmpty { lines.append("STStatusBarData: 上書き項目なし") }
        for key in keys {
            guard let entry = graph.resolve(bar.value(forKey: key)), entry.pairs != nil else {
                lines.append("\(key): （解決できません）")
                continue
            }
            let entryClass = graph.className(of: entry) ?? "?"
            var parts: [String] = []
            for k in (entry.pairs ?? []).map({ $0.0 }).filter({ $0 != "$class" }).sorted() {
                let v = graph.resolve(entry.value(forKey: k))
                switch v {
                case .string(let str): parts.append(str == "$null" ? "\(k)=null" : "\(k)=\"\(str)\"")
                case .int(let n): parts.append("\(k)=\(n)")
                case .bool(let b): parts.append("\(k)=\(b)")
                case .null, .none: parts.append("\(k)=null")
                case .other(let o): parts.append("\(k)=\(o)")
                default: parts.append("\(k)=（複合）")
                }
            }
            if key == "cellularEntry" || key == "secondaryCellularEntry" {
                lines.append("--- \(key) 全フィールド ---")
            }
            lines.append("\(key) [\(entryClass)]: \(parts.joined(separator: ", "))")
            if key == "cellularEntry" || key == "secondaryCellularEntry",
               let typeNum = graph.resolve(entry.value(forKey: "type"))?.intValue {
                lines.append("→ \(key) の通信表示: \(StatusBarArchive.networkLabel(forType: Int(typeNum)))（type=\(typeNum)）")
            }
        }
        return lines
    }

    /// 永続化（2.1.1）: 既存 archive に入っている項目（他ツールが書いた
    /// もの含む）を設定へ取り込み、適用時に消してしまわないようにする。
    /// 自分の設定が OFF の項目だけ既存値を採用する（マージ）。
    /// 2.2.2: 読回パーサを自前 bplist パーサへ差し替え（旧実装は UID
    /// 解決に全失敗し、マージが一度も働いていなかった）。
    private func mergeExistingArchiveIntoConfig(_ data: Data) {
        guard let graph = StatusBarArchive.parseGraph(data),
              let bar = graph.statusBarData else {
            appendLog("既存 archive を読めませんでした。適用すると新しい archive に置き換わります（適用前バックアップは保存されます）")
            return
        }
        func entry(_ key: String) -> StatusBarArchive.ArchiveNode? {
            graph.resolve(bar.value(forKey: key))
        }
        func disabled(_ key: String) -> Bool {
            guard let e = entry(key) else { return false }
            return (graph.resolve(e.value(forKey: "enabled"))?.boolValue ?? true) == false
        }
        if disabled("vpnEntry") { config.hideVPN = true }
        if disabled("locationEntry") { config.hideLocation = true }
        if disabled("rotationLockEntry") { config.hideRotationLock = true }
        if disabled("alarmEntry") { config.hideAlarm = true }
        if disabled("ringerSilenceEntry") { config.hideRingerSilence = true }
        if disabled("quietModeEntry") { config.hideQuietMode = true }
        if disabled("bluetoothEntry") { config.hideBluetooth = true }
        if let cell = entry("cellularEntry") {
            if !config.carrierOn,
               let name = graph.resolve(cell.value(forKey: "string"))?.stringValue,
               !name.isEmpty, name != "$null" {
                config.carrierOn = true
                config.carrier = name
            }
            if !config.gsmOn,
               let bars = graph.resolve(cell.value(forKey: "displayValue"))?.intValue {
                config.gsmOn = true
                config.gsmBars = max(0, min(4, Int(bars)))
            }
            if !config.networkTypeEnabled,
               let type = graph.resolve(cell.value(forKey: "type"))?.intValue {
                config.networkTypeOn = true
                config.cellularType = Int(type)
            }
        }
        if let wifi = entry("wifiEntry"), !config.wifiOn,
           let bars = graph.resolve(wifi.value(forKey: "displayValue"))?.intValue {
            config.wifiOn = true
            config.wifiBars = max(0, min(3, Int(bars)))
        }
        if let batt = entry("mainBatteryEntry"), !config.batteryOn,
           let cap = graph.resolve(batt.value(forKey: "capacity"))?.intValue {
            config.batteryOn = true
            config.battery = max(0, min(100, Int(cap)))
        }
    }

    // MARK: - 読み込み・適用・復元

    private func loadState() async {
        isLoading = true
        defer { isLoading = false }
        appendLog("読み込み開始")
        if let saved = try? Data(contentsOf: Self.configURL),
           let decoded = try? JSONDecoder().decode(SBArchiveConfig.self, from: saved) {
            config = decoded
        }
        let dirGrant = await wq.grantAccessAsync(path: Self.dirPath, requireWrite: true)
        appendLog("フォルダ認可: \(dirGrant.0) code=\(dirGrant.1) \(dirGrant.2)")
        fileExists = fm.fileExists(atPath: Self.filePath)
        appendLog("対象ファイル存在: \(fileExists)")
        let dirWritable = fm.isWritableFile(atPath: Self.dirPath)
        let fileWritable = !fileExists || fm.isWritableFile(atPath: Self.filePath)
        isWritable = dirWritable && fileWritable
        if fileExists, let data = try? Data(contentsOf: URL(fileURLWithPath: Self.filePath)) {
            diagnosticLines = describeArchive(data)
            mergeExistingArchiveIntoConfig(data)
            // 初回バックアップは上書きしない。
            if !fm.fileExists(atPath: Self.backupURL.path),
               !fm.fileExists(atPath: Self.noOriginalMarkerURL.path) {
                try? data.write(to: Self.backupURL, options: .atomic)
                mgExcludeFromCloudBackup(Self.backupURL)
                appendLog("初回バックアップを作成（\(data.count) バイト）")
            }
        } else {
            diagnosticLines = ["対象ファイルはまだありません（純正表示の状態）"]
            if !fm.fileExists(atPath: Self.backupURL.path),
               !fm.fileExists(atPath: Self.noOriginalMarkerURL.path) {
                try? Data().write(to: Self.noOriginalMarkerURL, options: .atomic)
                mgExcludeFromCloudBackup(Self.noOriginalMarkerURL)
                appendLog("初回時点で archive 無しを記録")
            }
        }
        statusNote = isWritable
            ? (fileExists ? "既存の上書き設定を読み込みました" : "上書きファイルはまだありません。適用すると新規作成します")
            : "利用不可：SpringBoard フォルダへ書き込めません（認可の戻り値：\(dirGrant.1)）。署名の App Group を確認してください"
    }

    private func apply() async {
        guard let data = StatusBarArchive.data(from: config) else {
            Alertinator.shared.alert(title: "archive を作れませんでした", body: "設定内容を確認してください。")
            return
        }
        if let problem = StatusBarArchive.validateForSystem(data) {
            appendLog("事前検証で中止: \(problem)")
            Alertinator.shared.alert(
                title: "事前検証で中止しました",
                body: "書き込む前に検証で止めました：\(problem)\n「ログを全部コピー」で詳細を送ってください。",
                actionLabel: "ログを全部コピー",
                action: { UIPasteboard.general.string = fullLogText() }
            )
            return
        }
        let dirGrant = await wq.grantAccessAsync(path: Self.dirPath, requireWrite: true)
        appendLog("書き込み前フォルダ認可: \(dirGrant.0) code=\(dirGrant.1) \(dirGrant.2)")
        let targetURL = URL(fileURLWithPath: Self.filePath)
        let previous = try? Data(contentsOf: targetURL)
        if let previous {
            try? previous.write(to: Self.preApplyURL, options: .atomic)
            mgExcludeFromCloudBackup(Self.preApplyURL)
        }
        if let previous,
           StatusBarArchive.parseGraph(previous)?.statusBarData == nil {
            appendLog("警告: 既存 archive が読めないため、正しい archive に置き換えます（他ツール分があっても引き継げません。適用前バックアップ保存済み）")
        }
        appendLog("書き込み開始: サイズ=\(data.count) 既存ファイル=\(previous != nil)")
        let res = writeFileAtomically(data, to: targetURL, createIfMissing: true)
        appendLog("書き込み結果: \(res.0) \(res.1)")
        guard res.0 else {
            Alertinator.shared.alert(
                title: "書き込みに失敗しました",
                body: res.1 + "\n\n「ログを全部コピー」で詳細をコピーして送ってください。",
                actionLabel: "ログを全部コピー",
                action: { UIPasteboard.general.string = fullLogText() }
            )
            return
        }
        let readback = try? Data(contentsOf: targetURL)
        guard readback == data else {
            appendLog("読回検証失敗: 読み戻しサイズ=\(readback?.count ?? -1)")
            if let previous {
                _ = writeFileAtomically(previous, to: targetURL, createIfMissing: true)
            } else {
                try? fm.removeItem(at: targetURL)
            }
            Alertinator.shared.alert(
                title: "読回検証に失敗したため戻しました",
                body: "書き込んだ内容と読み戻した内容が一致しなかったため、変更前の状態へ自動ロールバックしました。",
                actionLabel: "ログを全部コピー",
                action: { UIPasteboard.general.string = fullLogText() }
            )
            await loadState()
            return
        }
        appendLog("書き込み＋読回検証 成功")
        PendingApply.markStatusBarApplied(config)
        diagnosticLines = describeArchive(data)
        fileExists = true
        Haptic.shared.notify(.success)
        Alertinator.shared.alert(
            title: "ステータスバーの上書きを書き込みました",
            body: "反映には Respring が必要です。",
            actionLabel: "今すぐ Respring",
            action: { mgr.shouldRespring = true }
        )
    }

    private func confirmRestore() {
        Alertinator.shared.alert(
            title: "上書きを消して純正表示へ戻しますか？",
            body: "StatusBarOverrides.archive を削除します。反映には再起動が必要です（Respring だけだと SpringBoard が書き戻す場合があります）。初回バックアップは残ります。",
            actionLabel: "消して純正表示へ",
            action: { Task { await restore() } }
        )
    }

    private func restore() async {
        let dirGrant = await wq.grantAccessAsync(path: Self.dirPath, requireWrite: true)
        appendLog("復元前フォルダ認可: \(dirGrant.0) code=\(dirGrant.1) \(dirGrant.2)")
        let targetURL = URL(fileURLWithPath: Self.filePath)
        if let current = try? Data(contentsOf: targetURL) {
            try? current.write(to: Self.preApplyURL, options: .atomic)
            mgExcludeFromCloudBackup(Self.preApplyURL)
        }
        // 初回時点で archive があった場合はその内容へ、無かった場合は削除で純正へ。
        if fm.fileExists(atPath: Self.backupURL.path),
           let bak = try? Data(contentsOf: Self.backupURL), !bak.isEmpty {
            let res = writeFileAtomically(bak, to: targetURL, createIfMissing: true)
            appendLog("初回バックアップへ復元: \(res.0) \(res.1)")
            guard res.0, (try? Data(contentsOf: targetURL)) == bak else {
                Alertinator.shared.alert(title: "復元に失敗しました", body: res.1,
                                         actionLabel: "ログを全部コピー",
                                         action: { UIPasteboard.general.string = fullLogText() })
                return
            }
        } else {
            do {
                try fm.removeItem(at: targetURL)
                appendLog("archive を削除")
            } catch {
                appendLog("archive 削除失敗: \(error.localizedDescription)")
                Alertinator.shared.alert(title: "削除に失敗しました", body: error.localizedDescription,
                                         actionLabel: "ログを全部コピー",
                                         action: { UIPasteboard.general.string = fullLogText() })
                return
            }
        }
        config = SBArchiveConfig()
        try? fm.removeItem(at: Self.configURL)
        await loadState()
        Haptic.shared.notify(.success)
        Alertinator.shared.alert(
            title: "純正表示へ戻しました",
            body: "反映には再起動が必要です。Respring はしないでください（SpringBoard が上書きを書き戻す場合があります）。"
        )
    }
}
