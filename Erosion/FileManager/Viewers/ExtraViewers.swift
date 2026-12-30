//
//  ExtraViewers.swift
//  Erosion
//
//  1.2.0 で追加したファイルビューア3種（すべて読み取り専用）。
//  - 16進ビューア: オフセット + hex + ASCII、1行16バイト。
//    巨大ファイルは先頭 4MB までだけ読み込んで表示し、その旨を明示する。
//  - SQLite ビューア: SQLiteSnapshotHelper の複製（APFS clone）経由で
//    読み取り専用に開く。元ファイルには一切触れない。
//  - Mach-O ビューア: 自前パーサ（fat / thin 両対応、境界チェック必須）。
//  UI は日本語リテラル直書き。
//

import SwiftUI
import SQLite3
import Darwin

// MARK: - 共通

private nonisolated func extraViewerFileSize(_ url: URL) -> Int64 {
    var st = stat()
    guard stat(url.path, &st) == 0 else { return 0 }
    return Int64(st.st_size)
}

private nonisolated func extraViewerGrantReadIfNeeded(_ url: URL) {
    if !fm.isReadableFile(atPath: url.path) && !wq.hasActiveAccess(path: url.path) {
        _ = wq.grantAccess(path: url.path, requireWrite: false)
    }
}

// MARK: - 16進ビューア

struct HexViewer: View {
    @Environment(\.dismiss) private var dismiss
    let fileURL: URL

    private static let maxDisplayBytes = 4 * 1024 * 1024

    @State private var data = Data()
    @State private var fileSize: Int64 = 0
    @State private var loadError: String?
    @State private var jumpText = ""
    @State private var jumpTarget: Int?

    init(_ fileURL: URL) {
        self.fileURL = fileURL
    }

    private var lineCount: Int {
        (data.count + 15) / 16
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                headerBar
                Divider()
                if let loadError {
                    ContentUnavailableView {
                        Label("読み込めませんでした", systemImage: "exclamationmark.triangle")
                    } description: {
                        Text(loadError)
                    }
                } else if data.isEmpty {
                    ContentUnavailableView {
                        Label("空のファイルです", systemImage: "doc")
                    } description: {
                        Text("表示するバイトがありません。")
                    }
                } else {
                    ScrollViewReader { proxy in
                        ScrollView([.vertical, .horizontal]) {
                            LazyVStack(alignment: .leading, spacing: 0) {
                                ForEach(0..<lineCount, id: \.self) { line in
                                    Text(hexLine(line))
                                        .font(.system(size: 11, design: .monospaced))
                                        .lineLimit(1)
                                        .fixedSize(horizontal: true, vertical: false)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 1)
                                        .background(line % 2 == 0 ? Color.clear : Color.secondary.opacity(0.06))
                                        .id(line)
                                }
                            }
                            .padding(.vertical, 6)
                        }
                        .onChange(of: jumpTarget) { _, target in
                            guard let target else { return }
                            withAnimation {
                                proxy.scrollTo(target, anchor: .top)
                            }
                        }
                    }
                }
            }
            .navigationTitle("16進ビューア")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("閉じる") { dismiss() }
                }
            }
            .onAppear { load() }
        }
    }

    private var headerBar: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(fileURL.lastPathComponent)
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
                .truncationMode(.middle)
            Text(sizeNote)
                .font(.caption)
                .foregroundStyle(.secondary)
            HStack(spacing: 8) {
                TextField("オフセットへ移動（例：0x1000 または 4096）", text: $jumpText)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(.caption, design: .monospaced))
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .onSubmit { jump() }
                Button("移動") { jump() }
                    .buttonStyle(.bordered)
            }
        }
        .padding(10)
    }

    private var sizeNote: String {
        if fileSize > Int64(Self.maxDisplayBytes) {
            return "ファイルサイズ \(fileSize) バイトのうち、先頭 \(Self.maxDisplayBytes) バイト（4MB）までを表示しています。"
        }
        return "ファイルサイズ \(fileSize) バイトをすべて表示しています。1行16バイトです。"
    }

    private func load() {
        guard data.isEmpty, loadError == nil else { return }
        extraViewerGrantReadIfNeeded(fileURL)
        fileSize = extraViewerFileSize(fileURL)
        do {
            let handle = try FileHandle(forReadingFrom: fileURL)
            defer { try? handle.close() }
            data = try handle.read(upToCount: Self.maxDisplayBytes) ?? Data()
        } catch {
            loadError = error.localizedDescription
        }
    }

    private func jump() {
        let raw = jumpText.trimmingCharacters(in: .whitespacesAndNewlines)
        let value: Int?
        if raw.lowercased().hasPrefix("0x") {
            value = Int(raw.dropFirst(2), radix: 16)
        } else {
            value = Int(raw)
        }
        guard let value, value >= 0 else {
            Alertinator.shared.alert(title: "オフセットが不正です", body: "0 以上の10進数か、0x で始まる16進数を入力してください。")
            return
        }
        guard value < data.count else {
            Alertinator.shared.alert(title: "範囲外です", body: "表示中の範囲は 0 〜 \(max(data.count - 1, 0)) バイトです。")
            return
        }
        jumpTarget = value / 16
    }

    private func hexLine(_ line: Int) -> String {
        let start = line * 16
        let end = min(start + 16, data.count)
        var hexPart = ""
        var asciiPart = ""
        for i in start..<end {
            let byte = data[data.index(data.startIndex, offsetBy: i)]
            hexPart += String(format: "%02x ", byte)
            if i - start == 7 { hexPart += " " }
            asciiPart += (byte >= 0x20 && byte <= 0x7e) ? String(UnicodeScalar(byte)) : "."
        }
        let missing = 16 - (end - start)
        if missing > 0 {
            hexPart += String(repeating: "   ", count: missing)
            if end - start <= 8 { hexPart += " " }
        }
        return String(format: "%08x  ", start) + hexPart + " |" + asciiPart + "|"
    }
}

// MARK: - SQLite ビューア

struct SQLiteViewer: View {
    @Environment(\.dismiss) private var dismiss
    let fileURL: URL

    private static let rowLimit = 200

    @State private var tables: [String] = []
    @State private var selectedTable: String?
    @State private var columns: [String] = []
    @State private var rows: [[String]] = []
    @State private var truncated = false
    @State private var loadError: String?
    @State private var isLoading = false

    init(_ fileURL: URL) {
        self.fileURL = fileURL
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text(fileURL.lastPathComponent)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Text("複製（スナップショット）経由の読み取り専用表示です。元ファイルには書き込みません。行表示は最大 \(Self.rowLimit) 行までです。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    if isLoading {
                        HStack(spacing: 8) {
                            ProgressView()
                            Text("読み込み中…")
                                .foregroundStyle(.secondary)
                        }
                    }
                    if let loadError {
                        Text(loadError)
                            .font(.caption)
                            .foregroundStyle(.red)
                    }
                } header: {
                    HeaderLabel("SQLite ビューア", symbol: "cylinder.split.1x2")
                }

                if !tables.isEmpty {
                    Section {
                        ForEach(tables, id: \.self) { table in
                            Button {
                                loadRows(table: table)
                            } label: {
                                HStack {
                                    Image(systemName: "tablecells")
                                    Text(table)
                                        .foregroundStyle(Color.primary)
                                    Spacer()
                                    if selectedTable == table {
                                        Image(systemName: "checkmark")
                                            .foregroundStyle(Color.accentColor)
                                    }
                                }
                            }
                        }
                    } header: {
                        HeaderLabel("テーブル一覧（\(tables.count)件）", symbol: "list.bullet")
                    }
                }

                if let selectedTable {
                    Section {
                        if !columns.isEmpty {
                            Text(columns.joined(separator: " | "))
                                .font(.system(.caption, design: .monospaced).weight(.semibold))
                        }
                        ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                            Text(row.joined(separator: " | "))
                                .font(.system(.caption, design: .monospaced))
                                .textSelection(.enabled)
                        }
                        if rows.isEmpty && !isLoading {
                            Text("行がありません。")
                                .foregroundStyle(.secondary)
                        }
                        if truncated {
                            Text("上限 \(Self.rowLimit) 行を超えるため、以降は表示していません。")
                                .font(.caption)
                                .foregroundStyle(.orange)
                        }
                    } header: {
                        HeaderLabel("「\(selectedTable)」の行（\(rows.count)行表示）", symbol: "tablecells")
                    }
                }
            }
            .navigationTitle("SQLite ビューア")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("閉じる") { dismiss() }
                }
            }
            .onAppear { loadTables() }
        }
    }

    private func loadTables() {
        guard tables.isEmpty, !isLoading else { return }
        isLoading = true
        loadError = nil
        let path = fileURL.path
        Task.detached(priority: .userInitiated) {
            do {
                let names = try SQLiteSnapshotHelper.withClonedDatabase(at: path) { db in
                    SQLiteSnapshotHelper.allTables(in: db).sorted()
                }
                await MainActor.run {
                    tables = names
                    isLoading = false
                    if names.isEmpty {
                        loadError = "テーブルが見つかりませんでした。"
                    }
                }
            } catch {
                await MainActor.run {
                    isLoading = false
                    loadError = error.localizedDescription
                }
            }
        }
    }

    private func loadRows(table: String) {
        selectedTable = table
        columns = []
        rows = []
        truncated = false
        isLoading = true
        loadError = nil
        let path = fileURL.path
        let limit = Self.rowLimit
        Task.detached(priority: .userInitiated) {
            do {
                let result: (columns: [String], rows: [[String]], truncated: Bool) =
                    try SQLiteSnapshotHelper.withClonedDatabase(at: path) { db in
                        let quoted = "\"" + table.replacingOccurrences(of: "\"", with: "\"\"") + "\""
                        var cols: [String] = []
                        var infoStmt: OpaquePointer?
                        if sqlite3_prepare_v2(db, "PRAGMA table_info(\(quoted));", -1, &infoStmt, nil) == SQLITE_OK,
                           let infoStmt {
                            while sqlite3_step(infoStmt) == SQLITE_ROW {
                                if let name = SQLiteSnapshotHelper.stringCol(infoStmt, 1) {
                                    cols.append(name)
                                }
                            }
                        }
                        sqlite3_finalize(infoStmt)

                        var stmt: OpaquePointer?
                        let sql = "SELECT * FROM \(quoted) LIMIT \(limit + 1);"
                        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else {
                            let msg = String(cString: sqlite3_errmsg(db))
                            throw SQLiteSnapshotError.openFailed("行の読み取りに失敗しました：\(msg)")
                        }
                        defer { sqlite3_finalize(stmt) }
                        let colCount = Int(sqlite3_column_count(stmt))
                        if cols.isEmpty {
                            cols = (0..<colCount).map { idx in
                                sqlite3_column_name(stmt, Int32(idx)).map { String(cString: $0) } ?? "列\(idx)"
                            }
                        }
                        var outRows: [[String]] = []
                        var wasTruncated = false
                        while sqlite3_step(stmt) == SQLITE_ROW {
                            if outRows.count >= limit {
                                wasTruncated = true
                                break
                            }
                            var row: [String] = []
                            for idx in 0..<colCount {
                                let i = Int32(idx)
                                switch sqlite3_column_type(stmt, i) {
                                case SQLITE_NULL:
                                    row.append("NULL")
                                case SQLITE_INTEGER:
                                    row.append(String(sqlite3_column_int64(stmt, i)))
                                case SQLITE_FLOAT:
                                    row.append(String(sqlite3_column_double(stmt, i)))
                                case SQLITE_BLOB:
                                    row.append("<BLOB \(sqlite3_column_bytes(stmt, i))バイト>")
                                default:
                                    row.append(SQLiteSnapshotHelper.stringCol(stmt, i) ?? "")
                                }
                            }
                            outRows.append(row)
                        }
                        return (cols, outRows, wasTruncated)
                    }
                await MainActor.run {
                    columns = result.columns
                    rows = result.rows
                    truncated = result.truncated
                    isLoading = false
                }
            } catch {
                await MainActor.run {
                    isLoading = false
                    loadError = error.localizedDescription
                }
            }
        }
    }
}

// MARK: - Mach-O ビューア

struct MachOViewer: View {
    @Environment(\.dismiss) private var dismiss
    let fileURL: URL

    @State private var slices: [MachOSliceInfo] = []
    @State private var loadError: String?
    @State private var isLoading = false

    init(_ fileURL: URL) {
        self.fileURL = fileURL
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text(fileURL.lastPathComponent)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Text("自前パーサによる読み取り専用表示です。ファイルは変更しません。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    if isLoading {
                        HStack(spacing: 8) {
                            ProgressView()
                            Text("解析中…")
                                .foregroundStyle(.secondary)
                        }
                    }
                    if let loadError {
                        Text(loadError)
                            .font(.caption)
                            .foregroundStyle(.red)
                    }
                } header: {
                    HeaderLabel("Mach-O ビューア", symbol: "cpu")
                }

                ForEach(Array(slices.enumerated()), id: \.offset) { index, slice in
                    Section {
                        ForEach(slice.rows, id: \.label) { row in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(row.label)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                Text(row.value)
                                    .font(.system(.caption, design: .monospaced))
                                    .textSelection(.enabled)
                            }
                            .padding(.vertical, 1)
                        }
                    } header: {
                        HeaderLabel(slices.count > 1 ? "スライス \(index + 1)：\(slice.title)" : slice.title,
                                    symbol: "square.stack.3d.up")
                    }
                }
            }
            .navigationTitle("Mach-O ビューア")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("閉じる") { dismiss() }
                }
            }
            .onAppear { load() }
        }
    }

    private func load() {
        guard slices.isEmpty, !isLoading else { return }
        isLoading = true
        let url = fileURL
        Task.detached(priority: .userInitiated) {
            extraViewerGrantReadIfNeeded(url)
            do {
                let data = try Data(contentsOf: url, options: .mappedIfSafe)
                let parsed = try MachOParser.parse(data)
                await MainActor.run {
                    slices = parsed
                    isLoading = false
                }
            } catch {
                await MainActor.run {
                    isLoading = false
                    loadError = error.localizedDescription
                }
            }
        }
    }
}

nonisolated struct MachORow: Identifiable, Sendable {
    var id: String { label }
    let label: String
    let value: String
}

nonisolated struct MachOSliceInfo: Sendable {
    let title: String
    let rows: [MachORow]
}

nonisolated enum MachOParseError: LocalizedError {
    case notMachO
    case truncated(String)

    var errorDescription: String? {
        switch self {
        case .notMachO:
            return "Mach-O 形式ではありません（マジックが一致しません）。"
        case .truncated(let detail):
            return "ファイルが途中で切れているか、構造が壊れています：\(detail)"
        }
    }
}

/// 境界チェックつきの自前 Mach-O パーサ。fat / fat64 / thin（32・64bit、
/// 両エンディアン）に対応し、範囲外アクセスはすべてエラーにする。
nonisolated enum MachOParser {
    private struct Reader {
        let bytes: [UInt8]

        var count: Int { bytes.count }

        func inRange(_ offset: Int, _ length: Int) -> Bool {
            offset >= 0 && length >= 0 && offset <= count && length <= count - offset
        }

        func u8(_ offset: Int) -> UInt8? {
            inRange(offset, 1) ? bytes[offset] : nil
        }

        func u16(_ offset: Int, bigEndian: Bool) -> UInt16? {
            guard inRange(offset, 2) else { return nil }
            let a = UInt16(bytes[offset])
            let b = UInt16(bytes[offset + 1])
            return bigEndian ? (a << 8 | b) : (b << 8 | a)
        }

        func u32(_ offset: Int, bigEndian: Bool) -> UInt32? {
            guard inRange(offset, 4) else { return nil }
            var value: UInt32 = 0
            for i in 0..<4 {
                let byte = UInt32(bytes[offset + i])
                value |= bigEndian ? byte << (24 - 8 * i) : byte << (8 * i)
            }
            return value
        }

        func u64(_ offset: Int, bigEndian: Bool) -> UInt64? {
            guard inRange(offset, 8) else { return nil }
            var value: UInt64 = 0
            for i in 0..<8 {
                let byte = UInt64(bytes[offset + i])
                value |= bigEndian ? byte << (56 - 8 * i) : byte << (8 * i)
            }
            return value
        }

        func cString(_ offset: Int, maxLength: Int) -> String? {
            guard maxLength > 0, inRange(offset, 1) else { return nil }
            let limit = min(count, offset + maxLength)
            var end = offset
            while end < limit && bytes[end] != 0 {
                end += 1
            }
            return String(bytes: Array(bytes[offset..<end]), encoding: .utf8)
                ?? String(bytes: Array(bytes[offset..<end]), encoding: .isoLatin1)
        }

        func fixedName(_ offset: Int, length: Int) -> String {
            cString(offset, maxLength: length) ?? ""
        }
    }

    static func isMachOHeader(_ header: Data) -> Bool {
        guard header.count >= 4 else { return false }
        let b = [UInt8](header.prefix(4))
        let magics: [[UInt8]] = [
            [0xfe, 0xed, 0xfa, 0xcf], [0xcf, 0xfa, 0xed, 0xfe],
            [0xfe, 0xed, 0xfa, 0xce], [0xce, 0xfa, 0xed, 0xfe],
            [0xca, 0xfe, 0xba, 0xbe], [0xbe, 0xba, 0xfe, 0xca],
            [0xca, 0xfe, 0xba, 0xbf], [0xbf, 0xba, 0xfe, 0xca],
        ]
        return magics.contains(b)
    }

    static func parse(_ data: Data) throws -> [MachOSliceInfo] {
        let reader = Reader(bytes: [UInt8](data))
        guard reader.count >= 4 else { throw MachOParseError.notMachO }
        let magicBE = reader.u32(0, bigEndian: true) ?? 0
        switch magicBE {
        case 0xcafebabe, 0xcafebabf:
            return try parseFat(reader, is64: magicBE == 0xcafebabf, fatBigEndian: true)
        case 0xbebafeca, 0xbfbafeca:
            return try parseFat(reader, is64: magicBE == 0xbfbafeca, fatBigEndian: false)
        default:
            return [try parseThin(reader, base: 0, sliceSize: reader.count)]
        }
    }

    private static func parseFat(_ reader: Reader, is64: Bool, fatBigEndian: Bool) throws -> [MachOSliceInfo] {
        guard let count = reader.u32(4, bigEndian: fatBigEndian), count > 0, count <= 64 else {
            throw MachOParseError.truncated("fat ヘッダのアーキテクチャ数が不正です")
        }
        let entrySize = is64 ? 32 : 20
        var slices: [MachOSliceInfo] = []
        for i in 0..<Int(count) {
            let entry = 8 + i * entrySize
            guard reader.inRange(entry, entrySize) else {
                throw MachOParseError.truncated("fat エントリ \(i) が範囲外です")
            }
            let offset: Int
            let size: Int
            if is64 {
                guard let off = reader.u64(entry + 8, bigEndian: fatBigEndian),
                      let sz = reader.u64(entry + 16, bigEndian: fatBigEndian),
                      off <= UInt64(Int.max), sz <= UInt64(Int.max) else {
                    throw MachOParseError.truncated("fat64 エントリ \(i) の範囲が不正です")
                }
                offset = Int(off)
                size = Int(sz)
            } else {
                guard let off = reader.u32(entry + 8, bigEndian: fatBigEndian),
                      let sz = reader.u32(entry + 12, bigEndian: fatBigEndian) else {
                    throw MachOParseError.truncated("fat エントリ \(i) の範囲が不正です")
                }
                offset = Int(off)
                size = Int(sz)
            }
            guard reader.inRange(offset, size), size >= 28 else {
                throw MachOParseError.truncated("スライス \(i)（オフセット \(offset)、サイズ \(size)）が範囲外です")
            }
            slices.append(try parseThin(reader, base: offset, sliceSize: size))
        }
        return slices
    }

    private static func parseThin(_ reader: Reader, base: Int, sliceSize: Int) throws -> MachOSliceInfo {
        guard sliceSize >= 28, reader.inRange(base, 28) else {
            throw MachOParseError.truncated("Mach-O ヘッダが短すぎます")
        }
        let magicBE = reader.u32(base, bigEndian: true) ?? 0
        let is64: Bool
        let bigEndian: Bool
        switch magicBE {
        case 0xfeedfacf: is64 = true; bigEndian = true
        case 0xcffaedfe: is64 = true; bigEndian = false
        case 0xfeedface: is64 = false; bigEndian = true
        case 0xcefaedfe: is64 = false; bigEndian = false
        default: throw MachOParseError.notMachO
        }
        func u32(_ rel: Int) -> UInt32? { reader.u32(base + rel, bigEndian: bigEndian) }
        guard let cpuTypeRaw = u32(4),
              let cpuSubtypeRaw = u32(8),
              let fileType = u32(12),
              let ncmds = u32(16),
              let sizeofcmds = u32(20),
              let flags = u32(24) else {
            throw MachOParseError.truncated("Mach-O ヘッダを読めません")
        }
        let headerSize = is64 ? 32 : 28
        guard ncmds <= 4096,
              Int(sizeofcmds) <= sliceSize,
              headerSize + Int(sizeofcmds) <= sliceSize else {
            throw MachOParseError.truncated("ロードコマンド領域が範囲外です")
        }

        let cpuType = Int32(bitPattern: cpuTypeRaw)
        let cpuSubtype = Int32(bitPattern: cpuSubtypeRaw & 0x00ff_ffff)
        var rows: [MachORow] = []
        rows.append(MachORow(label: "CPU", value: "\(cpuName(cpuType))（cputype \(cpuType)、subtype \(cpuSubtype)）"))
        rows.append(MachORow(label: "形式", value: "\(is64 ? "64bit" : "32bit") / \(bigEndian ? "ビッグエンディアン" : "リトルエンディアン")"))
        rows.append(MachORow(label: "filetype", value: "\(fileTypeName(fileType))（\(fileType)）"))
        rows.append(MachORow(label: "flags", value: String(format: "0x%08x", flags) + flagNames(flags)))
        rows.append(MachORow(label: "ロードコマンド数", value: "\(ncmds)（合計 \(sizeofcmds) バイト）"))

        var segments: [String] = []
        var libraries: [String] = []
        var rpaths: [String] = []
        var installName: String?
        var uuid: String?
        var platformLine: String?
        var encryptionLine: String?
        var codeSignature: (offset: Int, size: Int)?

        var cursor = headerSize
        let commandsEnd = headerSize + Int(sizeofcmds)
        for _ in 0..<Int(ncmds) {
            guard cursor + 8 <= commandsEnd,
                  let cmd = u32(cursor),
                  let cmdSizeRaw = u32(cursor + 4) else {
                throw MachOParseError.truncated("ロードコマンドのヘッダが範囲外です")
            }
            let cmdSize = Int(cmdSizeRaw)
            guard cmdSize >= 8, cursor + cmdSize <= commandsEnd else {
                throw MachOParseError.truncated("ロードコマンド（0x\(String(cmd, radix: 16))）のサイズが不正です")
            }
            let cmdBase = base + cursor

            func cmdString(offsetField: Int) -> String? {
                guard let rel = reader.u32(cmdBase + offsetField, bigEndian: bigEndian),
                      Int(rel) < cmdSize else { return nil }
                return reader.cString(cmdBase + Int(rel), maxLength: cmdSize - Int(rel))
            }

            switch cmd {
            case 0x19: // LC_SEGMENT_64
                if cmdSize >= 72 {
                    let name = reader.fixedName(cmdBase + 8, length: 16)
                    let vmaddr = reader.u64(cmdBase + 24, bigEndian: bigEndian) ?? 0
                    let vmsize = reader.u64(cmdBase + 32, bigEndian: bigEndian) ?? 0
                    let fileoff = reader.u64(cmdBase + 40, bigEndian: bigEndian) ?? 0
                    let filesize = reader.u64(cmdBase + 48, bigEndian: bigEndian) ?? 0
                    let maxprot = reader.u32(cmdBase + 56, bigEndian: bigEndian) ?? 0
                    let initprot = reader.u32(cmdBase + 60, bigEndian: bigEndian) ?? 0
                    let nsects = reader.u32(cmdBase + 64, bigEndian: bigEndian) ?? 0
                    segments.append("\(name.isEmpty ? "(無名)" : name): vmaddr 0x\(String(vmaddr, radix: 16)) vmsize 0x\(String(vmsize, radix: 16)) fileoff \(fileoff) filesize \(filesize) maxprot \(protName(maxprot)) initprot \(protName(initprot)) セクション \(nsects)件")
                }
            case 0x1: // LC_SEGMENT
                if cmdSize >= 56 {
                    let name = reader.fixedName(cmdBase + 8, length: 16)
                    let vmaddr = reader.u32(cmdBase + 24, bigEndian: bigEndian) ?? 0
                    let vmsize = reader.u32(cmdBase + 28, bigEndian: bigEndian) ?? 0
                    let fileoff = reader.u32(cmdBase + 32, bigEndian: bigEndian) ?? 0
                    let filesize = reader.u32(cmdBase + 36, bigEndian: bigEndian) ?? 0
                    let maxprot = reader.u32(cmdBase + 40, bigEndian: bigEndian) ?? 0
                    let initprot = reader.u32(cmdBase + 44, bigEndian: bigEndian) ?? 0
                    let nsects = reader.u32(cmdBase + 48, bigEndian: bigEndian) ?? 0
                    segments.append("\(name.isEmpty ? "(無名)" : name): vmaddr 0x\(String(vmaddr, radix: 16)) vmsize 0x\(String(vmsize, radix: 16)) fileoff \(fileoff) filesize \(filesize) maxprot \(protName(maxprot)) initprot \(protName(initprot)) セクション \(nsects)件")
                }
            case 0xd: // LC_ID_DYLIB
                installName = cmdString(offsetField: 8)
            case 0xc, 0x8000_0018, 0x1f, 0x20, 0x23: // 依存ライブラリ系
                if let path = cmdString(offsetField: 8) {
                    libraries.append("\(dylibCommandName(cmd)): \(path)")
                }
            case 0x8000_001c: // LC_RPATH
                if let path = cmdString(offsetField: 8) {
                    rpaths.append(path)
                }
            case 0x1b: // LC_UUID
                if cmdSize >= 24, reader.inRange(cmdBase + 8, 16) {
                    let b = (0..<16).map { reader.bytes[cmdBase + 8 + $0] }
                    uuid = String(format: "%02x%02x%02x%02x-%02x%02x-%02x%02x-%02x%02x-%02x%02x%02x%02x%02x%02x",
                                  b[0], b[1], b[2], b[3], b[4], b[5], b[6], b[7],
                                  b[8], b[9], b[10], b[11], b[12], b[13], b[14], b[15]).uppercased()
                }
            case 0x32: // LC_BUILD_VERSION
                if cmdSize >= 24,
                   let platform = reader.u32(cmdBase + 8, bigEndian: bigEndian),
                   let minOS = reader.u32(cmdBase + 12, bigEndian: bigEndian),
                   let sdk = reader.u32(cmdBase + 16, bigEndian: bigEndian) {
                    platformLine = "\(platformName(platform)) / minOS \(versionString(minOS)) / SDK \(versionString(sdk))"
                }
            case 0x24, 0x25, 0x2f, 0x30: // LC_VERSION_MIN_*
                if cmdSize >= 16,
                   let version = reader.u32(cmdBase + 8, bigEndian: bigEndian),
                   let sdk = reader.u32(cmdBase + 12, bigEndian: bigEndian) {
                    let name: String
                    switch cmd {
                    case 0x24: name = "macOS"
                    case 0x25: name = "iOS"
                    case 0x2f: name = "tvOS"
                    default: name = "watchOS"
                    }
                    platformLine = "\(name) / minOS \(versionString(version)) / SDK \(versionString(sdk))"
                }
            case 0x21, 0x2c: // LC_ENCRYPTION_INFO(_64)
                if cmdSize >= 20,
                   let cryptID = reader.u32(cmdBase + 16, bigEndian: bigEndian) {
                    encryptionLine = cryptID == 0
                        ? "暗号化なし（cryptid 0）"
                        : "暗号化あり（cryptid \(cryptID)）"
                }
            case 0x1d: // LC_CODE_SIGNATURE
                if cmdSize >= 16,
                   let off = reader.u32(cmdBase + 8, bigEndian: bigEndian),
                   let size = reader.u32(cmdBase + 12, bigEndian: bigEndian) {
                    codeSignature = (Int(off), Int(size))
                }
            default:
                break
            }
            cursor += cmdSize
        }

        if let installName {
            rows.append(MachORow(label: "install name", value: installName))
        }
        if let uuid {
            rows.append(MachORow(label: "UUID", value: uuid))
        }
        if let platformLine {
            rows.append(MachORow(label: "プラットフォーム / minOS / SDK", value: platformLine))
        }
        rows.append(MachORow(label: "暗号化", value: encryptionLine ?? "暗号化情報コマンドなし"))
        if !segments.isEmpty {
            rows.append(MachORow(label: "セグメント（\(segments.count)件）", value: segments.joined(separator: "\n")))
        }
        if !libraries.isEmpty {
            rows.append(MachORow(label: "依存ライブラリ（\(libraries.count)件）", value: libraries.joined(separator: "\n")))
        }
        if !rpaths.isEmpty {
            rows.append(MachORow(label: "rpath（\(rpaths.count)件）", value: rpaths.joined(separator: "\n")))
        }
        rows.append(contentsOf: codeSignatureRows(reader, base: base, sliceSize: sliceSize, signature: codeSignature))

        return MachOSliceInfo(title: cpuName(cpuType), rows: rows)
    }

    private static func codeSignatureRows(_ reader: Reader, base: Int, sliceSize: Int,
                                          signature: (offset: Int, size: Int)?) -> [MachORow] {
        guard let signature, signature.size > 0 else {
            return [MachORow(label: "コード署名", value: "なし（LC_CODE_SIGNATURE がありません）")]
        }
        let start = base + signature.offset
        guard signature.offset >= 0, signature.size <= sliceSize,
              reader.inRange(start, min(signature.size, 12)),
              let magic = reader.u32(start, bigEndian: true) else {
            return [MachORow(label: "コード署名", value: "範囲外のため読めません（オフセット \(signature.offset)、サイズ \(signature.size)）")]
        }
        guard magic == 0xfade_0cc0,
              let totalLength = reader.u32(start + 4, bigEndian: true),
              let count = reader.u32(start + 8, bigEndian: true),
              count <= 256,
              Int(totalLength) <= signature.size else {
            return [MachORow(label: "コード署名", value: "SuperBlob 形式ではありません（magic 0x\(String(magic, radix: 16))）")]
        }

        var identifier: String?
        var teamID: String?
        var hasEntitlements = false
        var hasDEREntitlements = false

        for i in 0..<Int(count) {
            let indexEntry = start + 12 + i * 8
            guard reader.inRange(indexEntry, 8),
                  let blobOffset = reader.u32(indexEntry + 4, bigEndian: true),
                  Int(blobOffset) < Int(totalLength) else { continue }
            let blob = start + Int(blobOffset)
            guard reader.inRange(blob, 8),
                  let blobMagic = reader.u32(blob, bigEndian: true),
                  let blobLength = reader.u32(blob + 4, bigEndian: true),
                  Int(blobLength) >= 8,
                  Int(blobOffset) + Int(blobLength) <= Int(totalLength) else { continue }

            switch blobMagic {
            case 0xfade_0c02: // CodeDirectory
                if Int(blobLength) >= 44,
                   let version = reader.u32(blob + 8, bigEndian: true),
                   let identOffset = reader.u32(blob + 20, bigEndian: true),
                   Int(identOffset) < Int(blobLength) {
                    identifier = reader.cString(blob + Int(identOffset),
                                                maxLength: Int(blobLength) - Int(identOffset))
                    if version >= 0x2_0200, Int(blobLength) >= 52,
                       let teamOffset = reader.u32(blob + 48, bigEndian: true),
                       teamOffset > 0, Int(teamOffset) < Int(blobLength) {
                        teamID = reader.cString(blob + Int(teamOffset),
                                                maxLength: Int(blobLength) - Int(teamOffset))
                    }
                }
            case 0xfade_7171: // Entitlements (XML)
                hasEntitlements = true
            case 0xfade_7172: // DER Entitlements
                hasDEREntitlements = true
            default:
                break
            }
        }

        var rows = [MachORow(label: "コード署名", value: "あり（\(signature.size) バイト）")]
        rows.append(MachORow(label: "署名 identifier", value: identifier ?? "取得できません"))
        rows.append(MachORow(label: "署名 Team ID", value: teamID ?? "なし（adhoc 署名など）"))
        let entitlementsNote: String
        if hasEntitlements && hasDEREntitlements {
            entitlementsNote = "あり（XML + DER）"
        } else if hasEntitlements {
            entitlementsNote = "あり（XML）"
        } else if hasDEREntitlements {
            entitlementsNote = "あり（DER）"
        } else {
            entitlementsNote = "なし"
        }
        rows.append(MachORow(label: "entitlements", value: entitlementsNote))
        return rows
    }

    // MARK: 名前付け

    private static func cpuName(_ cpuType: Int32) -> String {
        switch cpuType {
        case 7: return "x86"
        case 0x0100_0007: return "x86_64"
        case 12: return "arm"
        case 0x0100_000c: return "arm64"
        case 0x0200_000c: return "arm64_32"
        case 18: return "ppc"
        case 0x0100_0012: return "ppc64"
        default: return "不明な CPU"
        }
    }

    private static func fileTypeName(_ fileType: UInt32) -> String {
        switch fileType {
        case 1: return "MH_OBJECT（オブジェクト）"
        case 2: return "MH_EXECUTE（実行ファイル）"
        case 3: return "MH_FVMLIB"
        case 4: return "MH_CORE"
        case 5: return "MH_PRELOAD"
        case 6: return "MH_DYLIB（共有ライブラリ）"
        case 7: return "MH_DYLINKER"
        case 8: return "MH_BUNDLE"
        case 9: return "MH_DYLIB_STUB"
        case 10: return "MH_DSYM"
        case 11: return "MH_KEXT_BUNDLE"
        default: return "不明"
        }
    }

    private static func flagNames(_ flags: UInt32) -> String {
        let table: [(UInt32, String)] = [
            (0x1, "NOUNDEFS"), (0x2, "INCRLINK"), (0x4, "DYLDLINK"),
            (0x8, "BINDATLOAD"), (0x10, "PREBOUND"), (0x20, "SPLIT_SEGS"),
            (0x80, "TWOLEVEL"), (0x100, "FORCE_FLAT"), (0x200, "NOMULTIDEFS"),
            (0x400, "NOFIXPREBINDING"), (0x800, "PREBINDABLE"),
            (0x1000, "ALLMODSBOUND"), (0x2000, "SUBSECTIONS_VIA_SYMBOLS"),
            (0x4000, "CANONICAL"), (0x8000, "WEAK_DEFINES"),
            (0x10000, "BINDS_TO_WEAK"), (0x20000, "ALLOW_STACK_EXECUTION"),
            (0x40000, "ROOT_SAFE"), (0x80000, "SETUID_SAFE"),
            (0x100000, "NO_REEXPORTED_DYLIBS"), (0x200000, "PIE"),
            (0x400000, "DEAD_STRIPPABLE_DYLIB"), (0x800000, "HAS_TLV_DESCRIPTORS"),
            (0x1000000, "NO_HEAP_EXECUTION"), (0x2000000, "APP_EXTENSION_SAFE"),
            (0x8000000, "NLIST_OUTOFSYNC_WITH_DYLDINFO"),
            (0x10000000, "SIM_SUPPORT"), (0x80000000, "DYLIB_IN_CACHE"),
        ]
        let names = table.filter { flags & $0.0 != 0 }.map { $0.1 }
        return names.isEmpty ? "" : "（" + names.joined(separator: ", ") + "）"
    }

    private static func protName(_ prot: UInt32) -> String {
        var result = ""
        result += (prot & 1) != 0 ? "r" : "-"
        result += (prot & 2) != 0 ? "w" : "-"
        result += (prot & 4) != 0 ? "x" : "-"
        return result
    }

    private static func dylibCommandName(_ cmd: UInt32) -> String {
        switch cmd {
        case 0xc: return "LC_LOAD_DYLIB"
        case 0x8000_0018: return "LC_LOAD_WEAK_DYLIB"
        case 0x1f: return "LC_REEXPORT_DYLIB"
        case 0x20: return "LC_LAZY_LOAD_DYLIB"
        case 0x23: return "LC_LOAD_UPWARD_DYLIB"
        default: return "0x\(String(cmd, radix: 16))"
        }
    }

    private static func platformName(_ platform: UInt32) -> String {
        switch platform {
        case 1: return "macOS"
        case 2: return "iOS"
        case 3: return "tvOS"
        case 4: return "watchOS"
        case 5: return "bridgeOS"
        case 6: return "Mac Catalyst"
        case 7: return "iOS シミュレータ"
        case 8: return "tvOS シミュレータ"
        case 9: return "watchOS シミュレータ"
        case 10: return "DriverKit"
        case 11: return "visionOS"
        case 12: return "visionOS シミュレータ"
        default: return "プラットフォーム \(platform)"
        }
    }

    private static func versionString(_ raw: UInt32) -> String {
        "\(raw >> 16).\((raw >> 8) & 0xff).\(raw & 0xff)"
    }
}
