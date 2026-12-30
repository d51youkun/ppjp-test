//
//  ArchiveExtractor.h
//  Erosion
//
//  1.2.0: tar / gz / bz2 / xz / deb / tgz などの解凍用に、システム
//  libarchive（/usr/lib/libarchive.2.dylib）を直接使う最小ラッパー。
//  SDK に archive.h が含まれないため、必要な関数プロトタイプと定数は
//  ここで自前宣言する（libarchive は BSD ライセンス）。
//
//  方式は Regitela（GPL-3.0）の「libarchive で展開し、エントリごとに
//  配置先を決める」やり方を仕様参照した自前実装で、コードは写していない。
//
//  安全策:
//  - ARCHIVE_EXTRACT_SECURE_SYMLINKS / SECURE_NODOTDOT /
//    SECURE_NOABSOLUTEPATHS を有効化する。
//  - 配置先は呼び出し側（Swift）のクロージャが絶対パスで決め、
//    nil を返したエントリは展開しない。
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface ArchiveExtractor : NSObject

/// アーカイブ内のエントリ名一覧を返す（展開前の事前検証用）。
/// 単体圧縮（.gz など）の場合は raw 形式として1件返ることがある。
+ (NSArray<NSString *> * _Nullable)listEntryPathsAtPath:(NSString *)path
                                                   error:(NSError **)error;

/// アーカイブを展開する。entryDestination はエントリ名を受け取り、
/// 展開先の絶対パスを返す。nil を返したエントリはスキップする。
+ (BOOL)extractArchiveAtPath:(NSString *)path
          entryDestination:(NSString * _Nullable (^)(NSString *entryPath,
                                                       BOOL isDirectory,
                                                       BOOL isSymlink))entryDestination
                       error:(NSError **)error;

@end

NS_ASSUME_NONNULL_END
