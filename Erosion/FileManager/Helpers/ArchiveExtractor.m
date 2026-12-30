//
//  ArchiveExtractor.m
//  Erosion
//
//  システム libarchive の最小ラッパー（詳細は ArchiveExtractor.h）。
//  Regitela（GPL-3.0）の方式を仕様参照した自前実装。
//

#import "ArchiveExtractor.h"

// MARK: - libarchive 自前宣言（SDK に archive.h が無いため）

struct archive;
struct archive_entry;

extern struct archive *archive_read_new(void);
extern int archive_read_support_filter_all(struct archive *);
extern int archive_read_support_format_all(struct archive *);
extern int archive_read_support_format_raw(struct archive *);
extern int archive_read_open_filename(struct archive *, const char *filename, size_t blockSize);
extern int archive_read_next_header(struct archive *, struct archive_entry **);
extern ssize_t archive_read_data(struct archive *, void *buffer, size_t size);
extern int archive_read_data_skip(struct archive *);
extern int archive_read_free(struct archive *);
extern const char *archive_error_string(struct archive *);

extern struct archive *archive_write_disk_new(void);
extern int archive_write_disk_set_options(struct archive *, int flags);
extern int archive_write_disk_set_standard_lookup(struct archive *);
extern int archive_write_header(struct archive *, struct archive_entry *);
extern ssize_t archive_write_data(struct archive *, const void *buffer, size_t size);
extern int archive_write_finish_entry(struct archive *);
extern int archive_write_close(struct archive *);
extern int archive_write_free(struct archive *);

extern const char *archive_entry_pathname(struct archive_entry *);
extern void archive_entry_set_pathname(struct archive_entry *, const char *);
extern int archive_entry_filetype(struct archive_entry *);

// libarchive の戻り値
enum {
    kArchiveOK = 0,
    kArchiveEOF = 1,
    kArchiveRetry = -10,
    kArchiveWarn = -20,
    kArchiveFailed = -25,
    kArchiveFatal = -30,
};

// archive_entry_filetype() の値（mode_t のファイル種別ビット）
enum {
    kAEIFDIR = 0040000,
    kAEIFREG = 0100000,
    kAEIFLNK = 0120000,
};

// archive_write_disk_set_options() のフラグ
enum {
    kExtractPerm = 0x0002,
    kExtractTime = 0x0004,
    kExtractSecureSymlinks = 0x0100,
    kExtractSecureNoDotDot = 0x0200,
    kExtractSecureNoAbsolutePaths = 0x10000,
};

static NSError *ArchiveExtractorError(NSString *message) {
    return [NSError errorWithDomain:@"Erosion.ArchiveExtractor"
                               code:1
                           userInfo:@{NSLocalizedDescriptionKey: message ?: @"アーカイブの処理に失敗しました"}];
}

static NSString *ArchiveErrorMessage(struct archive *archive, NSString *fallback) {
    const char *raw = archive ? archive_error_string(archive) : NULL;
    if (raw && raw[0] != '\0') {
        return [NSString stringWithUTF8String:raw] ?: fallback;
    }
    return fallback;
}

static struct archive *ArchiveExtractorOpenReader(NSString *path, NSError **error) {
    struct archive *reader = archive_read_new();
    if (!reader) {
        if (error) *error = ArchiveExtractorError(@"libarchive の初期化に失敗しました");
        return NULL;
    }
    archive_read_support_filter_all(reader);
    archive_read_support_format_all(reader);
    // 単体圧縮（.gz / .bz2 / .xz）は raw 形式として読む。
    // tar 系は形式判定のスコアで tar 側が選ばれる。
    archive_read_support_format_raw(reader);
    int rc = archive_read_open_filename(reader, path.fileSystemRepresentation, 64 * 1024);
    if (rc != kArchiveOK) {
        if (error) {
            *error = ArchiveExtractorError(
                [NSString stringWithFormat:@"アーカイブを開けません：%@",
                     ArchiveErrorMessage(reader, @"不明なエラー")]);
        }
        archive_read_free(reader);
        return NULL;
    }
    return reader;
}

@implementation ArchiveExtractor

+ (NSArray<NSString *> *)listEntryPathsAtPath:(NSString *)path error:(NSError **)error {
    struct archive *reader = ArchiveExtractorOpenReader(path, error);
    if (!reader) return nil;

    NSMutableArray<NSString *> *names = [NSMutableArray array];
    struct archive_entry *entry = NULL;
    int rc;
    while ((rc = archive_read_next_header(reader, &entry)) == kArchiveOK) {
        const char *rawName = archive_entry_pathname(entry);
        NSString *name = rawName ? [NSString stringWithUTF8String:rawName] : nil;
        [names addObject:name ?: @""];
        archive_read_data_skip(reader);
        if (names.count > 100000) break;
    }
    archive_read_free(reader);

    if (rc != kArchiveEOF && rc != kArchiveOK && names.count == 0) {
        if (error) *error = ArchiveExtractorError(@"アーカイブの内容を読み取れませんでした（形式が違うか壊れています）");
        return nil;
    }
    return [names copy];
}

+ (BOOL)extractArchiveAtPath:(NSString *)path
          entryDestination:(NSString * _Nullable (^)(NSString *, BOOL, BOOL))entryDestination
                       error:(NSError **)error {
    struct archive *reader = ArchiveExtractorOpenReader(path, error);
    if (!reader) return NO;

    struct archive *writer = archive_write_disk_new();
    if (!writer) {
        archive_read_free(reader);
        if (error) *error = ArchiveExtractorError(@"libarchive（書き込み側）の初期化に失敗しました");
        return NO;
    }
    archive_write_disk_set_options(writer,
                                   kExtractPerm | kExtractTime |
                                   kExtractSecureSymlinks |
                                   kExtractSecureNoDotDot |
                                   kExtractSecureNoAbsolutePaths);
    archive_write_disk_set_standard_lookup(writer);

    BOOL success = YES;
    NSString *failureMessage = nil;
    NSInteger extractedCount = 0;
    struct archive_entry *entry = NULL;
    int rc;
    while ((rc = archive_read_next_header(reader, &entry)) == kArchiveOK) {
        const char *rawName = archive_entry_pathname(entry);
        NSString *name = rawName ? [NSString stringWithUTF8String:rawName] : nil;
        if (!name || name.length == 0) {
            archive_read_data_skip(reader);
            continue;
        }
        int filetype = archive_entry_filetype(entry);
        BOOL isDirectory = (filetype == kAEIFDIR);
        BOOL isSymlink = (filetype == kAEIFLNK);

        NSString *destination = entryDestination ? entryDestination(name, isDirectory, isSymlink) : nil;
        if (!destination) {
            archive_read_data_skip(reader);
            continue;
        }

        archive_entry_set_pathname(entry, destination.fileSystemRepresentation);
        int writeRC = archive_write_header(writer, entry);
        if (writeRC < kArchiveWarn) {
            success = NO;
            failureMessage = [NSString stringWithFormat:@"「%@」を書き込めません：%@",
                                  name, ArchiveErrorMessage(writer, @"不明なエラー")];
            break;
        }
        if (writeRC == kArchiveWarn && !failureMessage) {
            // 警告（所有者設定不可など）は致命的ではないので続行する。
            NSLog(@"(archive) warning for %@: %@", name,
                  ArchiveErrorMessage(writer, @"警告"));
        }

        if (!isDirectory) {
            char buffer[64 * 1024];
            ssize_t readBytes;
            BOOL entryFailed = NO;
            while ((readBytes = archive_read_data(reader, buffer, sizeof(buffer))) > 0) {
                ssize_t written = archive_write_data(writer, buffer, (size_t)readBytes);
                if (written < 0) {
                    success = NO;
                    entryFailed = YES;
                    failureMessage = [NSString stringWithFormat:@"「%@」の書き込みに失敗しました：%@",
                                          name, ArchiveErrorMessage(writer, @"不明なエラー")];
                    break;
                }
            }
            if (entryFailed) break;
            if (readBytes < kArchiveWarn) {
                success = NO;
                failureMessage = [NSString stringWithFormat:@"「%@」の読み取りに失敗しました：%@",
                                      name, ArchiveErrorMessage(reader, @"不明なエラー")];
                break;
            }
        }
        archive_write_finish_entry(writer);
        extractedCount += 1;
    }

    if (success && rc != kArchiveEOF && rc != kArchiveOK) {
        success = NO;
        failureMessage = [NSString stringWithFormat:@"アーカイブの読み取りに失敗しました：%@",
                              ArchiveErrorMessage(reader, @"不明なエラー")];
    }
    if (success && extractedCount == 0) {
        success = NO;
        failureMessage = @"展開できるエントリがありませんでした";
    }

    archive_write_close(writer);
    archive_write_free(writer);
    archive_read_free(reader);

    if (!success && error) {
        *error = ArchiveExtractorError(failureMessage);
    }
    return success;
}

@end
