# Gestalt+（ゲシュタルトプラス）

> **⚠️ 事故と実験版 2.2.9 について**
> 2.2.4／2.2.5 で、実機がアクティベーションロック画面へ飛ばされ、
> リカバリーモードでの強制復元が必要になる重大事故が起きました。
> 2.2.4／2.2.5 は使用禁止です。原因最有力は書き込み直前の「掃除」
> （スロット一括同期＋純正キー除去）と、開いただけで希望状態全体を
> 書き戻す自動再適用です。対策版 2.2.6 では、掃除・自動再適用・
> 希望状態の全体書き戻し・CacheData スロット書き込みを全廃し、
> 起動時は読み取り専用、想定外差分があれば書き込み中止にしました。
> 実験版 2.2.9 は 2.2.6 を土台に、「カメラ音無効化」専用タブ
> （既存7タブ＋1の計8タブ）へシャッター音関係を集約した
> 手元渡し実験版です。第1段はシャッター音3スロットだけの
> 単独トグル、第2段は第1段で効かなかった場合の地域偽装
> プリセット（RegionCode J→LL の1キーだけ、RegionInfo・
> 規制モデル不触）で、同時適用禁止。どちらも危険項目解錠＋
> 二重確認＋差分プレビュー＋スナップショット＋読回検証＋
> ロールバックを経た単独適用のみです。アプリソースは
> 2.2.6 のままで、2.2.9 はソースに載せていません。
> 2.2.8 修正：未適用判定を実差分ベースに変更（適用済みで現在値と
> 一致する機種名・Dynamic Island 位置調整の選択は未適用に数えない）。
> 希望状態・再適用・戻り検出・永続化まわりは全部削除（旧希望状態
> データは起動時に破棄、書き込みなし）。カメラ音無効化タブとホームに
> 「他の未適用選択を全部取り消す」ボタン（書き込みなし）を追加。
> 2.2.9 修正：地域偽装（RegionCode=LL）適用済み状態でセルラー強め等を
> 適用すると中央ガードが誤判定で中止する問題を修正。候補は現在値基準で
> 対象キーだけ差し替え、既存 RegionCode=LL は保持して他機能適用を止めない
> （ガード自体は維持）。エラー列挙は件数＋先頭3件に短縮。
> 前回アクティベーションロックに飛ばされリカバリーモード強制復元が
> 必要になった。バックアップ必須。再発の可能性あり。
> 「安全」とは断定しません。適用は自己責任です。

iPadOS 27.3 Beta 1 に対応明記がありコードが公開されている MobileGestalt 系ツール
（Erosion 本家／Erosion-CN／GestaltX／GestaltEdit／WorstGestalt／Terrain／M7C10／
Regitela／WQFiles／Cardboard）の機能を全部集めた集大成です。
土台は Erosion-CN（Kianuni/Erosion-CN、GPL-3.0）の日本語ローカライズ版で、
Bundle ID・App Group・純正バックアップは引き継ぎます（上書きインストール可）。

- UI 全体を日本語化（既定言語: 日本語、設定で簡体字中国語 / English / システム追随へ切替可）
- 署名経路の互換性改善: 企業証明書（KSign / ESign 等）で App Group が剥がれた場合の
  hotd0g フォールバック、無料 Apple ID 署名（group.&lt;bundleID&gt;.&lt;TeamID&gt; 形式）への追随
- 1.1.0 で Misaka26 / Nugget の機能カタログを追加（下表）
- 1.1.1 でステータスバーのクイック操作（VPN アイコン非表示・電波強度）、
  機種偽装先に iPad Pro M5 全モデル（セルラー含む）、CarPlay 強制有効化（実験）を追加
- 1.2.0 でファイルビューア3種（16進／SQLite／Mach-O）、
  アーカイブ解凍（tar / gz / bz2 / xz / deb / tgz、システム libarchive）、
  外部形式バックアップ復元（IconTweak2 / Apps Manager / IconTweak フォルダ）、
  地域15か国選択、worse_query 生ツールを追加
- 2.0.0「Gestalt+」で集大成化: 新アイコン、iPad向け2ペインUI（サイドバー＋詳細）、
  ホームの端末状態ダッシュボード＋機能検索、オンライン壁紙カタログ（Terrain系）、
  容量分析・重複検出・ハッシュ計算・Tweakプロファイル・端末診断・PureKFDリポジトリ閲覧
  （Cardboard／WQFiles／M7C10系）、代替アイコン切替、
  監視モード切替（Regitela系、危険項目解錠＋二重確認＋変更前バックアップ＋復元導線）
- 2.0.2 でステータスバー上書きを iOS 27 形式（StatusBarOverrides.archive）へ移行し
  VPN アイコン非表示が実機成功。CarPlay は標準＋強めで設定項目が出現（ページは空白）
- 2.1.0 で CarPlay 強め2（Telephony 系・運転中の集中モード・Siri・AWDL・
  AirPlay ミラーリング・セルラーデータ・テザリングの10キー、CacheExtra＋
  解決できる CacheData スロット両書き）と診断拡張・車載機接続手順案内を追加。
  設定ページは pluginDoesNotExist（iPad では設定プラグイン未登録）で開けない
  可能性が高く、ゴールは車載機への有線接続で映るかどうか
- 2.1.0 でセルラー完全偽装・強め（セルラー版 ProductType＋Telephony／
  CellularData／HasBaseband／APN 等16キー両書き、診断コピー付き）も追加。
  モデム／eSIM は増えず通信はできない。地域・規制モデルには触れない
- 2.1.0 で Dynamic Island 段階プリセット（標準=対応フラグのみ／
  強め=画面サブタイプ2556偽装・危険項目解錠必須・診断コピー付き）、
  プライバシーインジケーター非表示の実験トグル（マイク／カメラ／
  画面収録、効かない見込みを明記）を追加。ロック画面両端ボタンは
  実機ログで設定構造不在が確定したため利用不可表示に整理
- Dynamic Island 標準（フラグのみ）は実機確認済み：iPad Pro M5 /
  iPadOS 27.3 Beta 1 で島が表示された。ただし横向きでは画面上端中央に
  細いピル状で半分切れたように表示され、希望位置（横=インカメラの下／
  縦=トップボタン面中央）とは不一致。2.2.0 で位置調整実験として
  画面サブタイプ選択（2556 / 2796 / 2976 / 2622 / 2868 / 2736、
  危険項目解錠必須）を追加。座標を直接指定するキーは公開仕様に無く、
  位置はサブタイプ＋SpringBoard 自動配置任せ
- セルラー完全偽装・強めは実機確認済み（2026-12-31）：適用すると
  設定に「モバイル通信」と機内モードが出現し、モバイルデータ通信
  ページと eSIM 追加 QR 画面まで開ける。ステータスバー右上に
  セルラー電波アイコンも出る。ただし QR 自体は空白で、実際の
  eSIM 追加・通信は不可（モデム／eSIM 実体なし、EID 等の実在判定を
  通らない）。手順は危険項目解錠→強め ON→適用→冷再起動。
  2.1.0 時点の「何も変わらなかった」は適用経路・再起動条件・
  マージ不具合等で効いていなかった可能性がある
- 2.2.0 でステータスバー通信表示（5G / 5G+ / 5GA / 5G UW / 5G UC /
  5GE / LTE / LTE-A / LTE+ / 4G / 3G / EDGE / GPRS / 1x / 衛星 /
  なし / 圏外 / カスタム文字列・実験）変更を追加。archive 形式は
  cellularEntry の type 値、旧形式は dataNetworkType へ同じ番号で書く。
  Wi-Fi モデルでも通信表示だけで cellularEntry（電波4本）を書くが、
  2.2.0 実機確認で iPad Wi-Fi モデルでは type 部分だけでは表示が
  出なかった（洋平報告「5g+とか使えん」）。2.2.1 で表示方式を追加し、
  既定を「キャリア名併記（iPad向け）」にした：type に加えて実際に
  表示されるキャリア名文字列へ「5G+」等を併記＋suffix 併記＋電波4本。
  「全部入り」は第2キャリア・バッジにも併記、「標準」は type のみ。
  併記で実際に見えるかは実機未確認（2.2.2 時点でも洋平報告
  「5g+とかはできない」：セルラー強め適用済みで電波アイコンは
  出るが「5G+」文字は出ない）。2.2.3 で表示方式3「全部入り＋
  Wi-Fi非表示＋パンくず併記」、セルラー強め＋5G+ 組み合わせ
  プリセット、順番つき手順、診断へのセルラー強め ON/OFF 併記を
  追加した。2.2.1 実機ログで、archive が
  あるのに診断が「STStatusBarData が見つかりません」となる読回
  バグが判明（binary plist の UID 参照を辞書と誤認し全解決失敗。
  生成側 archive は正常で、既存項目マージも働いていなかった）。
  2.2.2 で自前 bplist パーサへ差し替え、診断に $top／root キーと
  クラス定義一覧を出すようにした
- 2.2.8 実験版（build 62、手元渡しのみ・アプリソース未掲載）：未適用判定を実差分ベース化、希望状態・再適用・戻り検出・永続化を全廃、未適用選択の破棄ボタン追加。
- 2.2.7 実験版（build 61、手元渡しのみ・アプリソース未掲載）：
  2.2.6 対策版を土台に、掃除・自動再適用・全体書き戻しは切った
  まま、「カメラ音無効化」専用タブ（ホーム／Gestalt／
  カメラ音無効化／ステータスバー／壁紙・外観／ファイル・ツール／
  プロファイル・バックアップ／設定・診断の計8タブ）へ
  シャッター音関係を集約した。第1段はシャッター音3スロット
  （DeviceSupportsRegionalCameraShutterRelaxation=true、
  KeyboardMutePreservesRegionalShutterClickBehavior=false、
  同 LegacyDevices=false）だけの単独トグル。第2段は第1段で
  効かなかった場合の地域偽装プリセットで、書くキーは
  CacheExtra RegionCode（h63QSdBCiT/z0WU6rdQv6Q）J→LL の
  1件だけ（RegionInfo／RegionInfoFromSysconfig／規制モデル
  A3357／Supervised Mode 不触、OFF で純正 J へ戻す）。
  第1段と第2段は同時適用禁止。他の未適用変更がある場合は
  中止し、希望状態へ保存せず自動再適用もしない。中央ガード
  mgSafetyGuard226 の例外は第1段3スロットと第2段 RegionCode
  1キーだけで、他の CacheData 差分・同時変更・想定外キーは
  中止。Siri AI 劣化・アクティベーション再発リスクを明記。
  実効性・再起動後の維持・アクティベーションへの影響は
  実機未確認。
- 2.2.6 対策版：上記事故を受け、掃除・自動再適用・全体書き戻し・
  スロット書き込みを全廃。シャッター音無効化と CarPlay 強め2は
  利用不可、セルラー強め／CarPlay 標準は CacheExtra 分のみ。
- 2.2.5 でシャッター音無効化を強化（**使用禁止・事故版**）：Nugget の地域制限解除は
  RegionCode 偽装方式で、日本版では Siri AI が旧表示に落ちた実例が
  あるため使わない。Erosion-CN 上流の実験スロット3件
  （DeviceSupportsRegionalCameraShutterRelaxation=true、
  KeyboardMutePreservesRegionalShutterClickBehavior=false、
  同 LegacyDevices=false。ハッシュは MD5("MGCopyAnswer"+キー名)
  形式で検証済み）だけを CacheData スロットへ書き、CacheExtra には
  書かない（2.2.4 の掃除でスロット専用キーは除去され、再起動時の
  全体再構築の引き金にならない）。地域・規制モデル（A3357）不触。
  診断コピー（3スロットの現在値・純正値・目標値と RegionCode）と
  確認手順（ON→適用→冷再起動→消音モードで撮影、Siri AI 維持確認）
  を追加。希望状態・戻り検出・自動再適用の対象。実効性は実機未確認
- 2.2.4 で純正再起動対策をさらに強化：2.2.3 の掃除でも実機で
  編集が消えたため、書き込み直前の掃除を一般化（平文キーの
  CacheExtra 除去、壁紙パララックスをハッシュ形式キーへ変更、
  スロットを持つ Bool キーの CacheData 同期、スロット専用キーの
  CacheExtra 除去）。ホームに「永続化診断をコピー」を追加
  （inode・サイズ・所有権・mode・mtime・CacheExtra キー一覧
  ハッシュ・純正との追加/削除/値変更キー・CacheData 差分
  オフセット・スロット不一致・希望状態との差分）。適用直後と
  純正再起動後の2回分を比べると、ファイル再構築かキー戻しか
  切り分けられる。上流 Erosion-CN は原位書き込み＋非キャッシュ
  キー注入なしで再起動後も残ると明記するが、iPadOS 27.3 Beta 1
  実機では消える報告が続いており、2.2.4 で残るかは実機未確認。
  消えた場合は Gestalt+ を開けば自動再適用（既定 ON）で戻る
- 2.2.3 で純正再起動対策を強化：書き込み直前に非キャッシュキー
  （RegionInfo 等）とスロット専用キーを CacheExtra から必ず掃除
  （一括適用経路でも。混入すると起動時キャッシュ校验で全体再構築
  され編集が全部消えるため）、起動時自動再適用を既定 ON 化、
  再適用対象に CacheData スロットとステータスバー上書きを追加、
  ホームに「再起動で残る／消える／開けば直る」一覧と
  gestaltplus://reapply 導線（ショートカット用）を追加。
  常駐不可のため再起動後は Gestalt+ を1回開く必要がある
- 2.2.0 で永続化を追加：適用直前に実機状態を読み直して自分の差分
  だけを差し替えるマージ書き込み（他ツールのキーを古い
  スナップショットで上書きしない。CacheData 競合時は中止）、
  希望状態プロファイル（最後に適用した状態を保存し、ホームで
  「戻っている項目 N 件」検出＋差分確認つき全部再適用＋書き出し、
  起動時自動再適用オプション既定 OFF）。常駐は不可能なため
  「アプリを開いたときに直す」形。ステータスバー archive も
  既存項目を設定へ取り込んでから書くマージ方式にした
- 2.2.0 でタブ分けUIに再構成：ホーム／Gestalt／ステータスバー／
  壁紙・外観／ファイル・ツール／プロファイル・バックアップ／
  設定・診断。全機能を Gestalt+ 一本で管理し、各タブの変更は
  「未適用の変更 N 件」として溜まってホームから差分確認つきで
  1回で全部適用（一括適用）できる。機能検索は維持

上流: https://github.com/Kianuni/Erosion-CN
ライセンス: GPL-3.0（LICENSE 参照）

対象端末は iPad Pro 11インチ（M5）512GB、iPad17,1、日本版 A3357、
RegionCode J / J/A、iPadOS 27.3 Beta 1（24C5037i）です。
このビルドが worse_query / hotd0g 系の最終対応のため、OS 更新は前提にしません。

## ライセンスと実装方針

- Misaka26（straight-tamago/misaka26）はソース非公開でライセンスがありません。
  コード・バイナリ・文字列・UI 資産はコピーせず、機能名と公開されている
  MobileGestalt キーという事実だけを仕様参照して自前実装しています。
- Nugget（leminlimez/Nugget）は AGPL-3.0 です。配送経路の
  partial restore / sparserestore / BookRestore は iOS 27 で
  データ損失警告があるため一切使いません。キー・パス・構造体レイアウトという
  事実だけを仕様参照して自前実装し、同梱素材（eligibility plist、
  PosterBoard テンプレート、sqlite）は持ち込んでいません。
- アーカイブ解凍は Regitela（GPL-3.0）の「システム libarchive で展開し、
  エントリごとに配置先を決める」方式を仕様参照した自前実装で、
  コードは写していません（クレジット：Regitela、GPL-3.0）。
- 書き込みは端末内 worse_query / hotd0g 経路で届く範囲だけです。
  届かない項目は UI に「利用不可」と理由を表示し、できるふりはしません。

## 安全装置

- 純正 OriginalGestalt バックアップは上書き・汚染しません
  （初回採取のみ、二重保管、SHA-256 検証つき）。
- ワンタップ復元と「クリアしてキャッシュを再構築」→冷再起動
  （電源オフ→オン）の導線を維持しています。
- 変更前バックアップ、差分表示、失敗時の自動ロールバックを付けています。
- 危険な組み合わせをガードしています: SiriHub 有効化（iPad で Siri が固まる）、
  Audio Intelligence 強開（純正 OFF）、Personal Translator 誤 OFF（純正 ON）、
  Internal Settings と Apple Intelligence の競合、日本版での地域・規制モデル
  偽装（Siri AI が旧 Apple Intelligence 表示に落ちる実例あり）、
  機種偽装時の Face ID / Wi-Fi 破損警告。
- iPhone 専用プリセットは iPad では非表示か警告付きです。
- 署名は KSign＋khoindvn 企業証明書（「証明書 Bundle ID を使う」推奨）、
  最悪 AppNextStore。App Group が剥がれる署名でも落ちず、理由を表示します。
- 秘密情報（パスワード、API キー、トークン、証明書）は入れていません。

## 機能対応表

分類: 1 = MobileGestalt（CacheExtra / CacheData）で実装、
2 = コンテナ系ファイルアクセスで実装、
3 = iPadOS 27.3 Beta 1 では不可能（UI に「利用不可」と理由を表示）。
実機確認欄が「要」のものは、実機で確認するまで「対応済み」とは書きません。

### Misaka26

| 機能名 | 分類 | 実装方法 | 実機確認 |
|---|---|---|---|
| TrollPad（マルチタスク） | 3 | iPhone 専用。iPad では idiom 偽装で Face ID / Wi-Fi 破損の危険があるため無効化表示。既に ON の場合だけ OFF 可 | 不要 |
| PWM 有効化 | 1 | CacheExtra `6IejgN+1Fmu5/QrZFOIeNw`＋CacheData スロット二重書き | 要 |
| SRD モード | 1 | CacheExtra `XYlJKKkj2hztRP1NWWnhlw`。界面フラグのみで本物の SRD 権限は得られない旨を警告 | 要 |
| M/Pro チップ向けゲームの App Store インストール許可 | 3 | キーが公開されていない。M5 は元々対象側のため不要と表示 | 不要 |
| Dynamic Island | 1 | CacheExtra `YlEtTtHlNesRBMal1CqRaA` のみ。iPad では画面サブタイプ偽装を行わず警告付き | 要 |
| 充電上限 | 1 | CacheExtra `37NVydb//GP/GrhuTN+exg` | 要 |
| 起動音 | 1 | CacheExtra `QHxt+hGLaBPbQJbXiUJX3w` | 要 |
| Stage Manager | 1 | CacheExtra `qeaj75wk3HF4DwQ8qbIi7g`。M5 は純正対応、OFF 方向は実験的 | 要 |
| シャッター音無効化 | 1 | 実験版 2.2.8「カメラ音無効化」タブで第1段3スロット単独トグル＋第2段地域偽装（RegionCode 1キー、同時適用禁止、危険項目解錠＋二重確認＋差分プレビュー）。アプリソース未掲載 | 要 |
| 常時表示（AoD） | 1 | CacheExtra `2OOJf1VhaM7NxfRok3HbWQ`＋`j8/Omm6s1lsmTDFsXjsBfA`。焼き付き・電池警告付き | 要 |
| AoD Vibrancy | 1 | CacheExtra `ykpu7qyhqFweVMKtxNylWA`。AoD 有効時のみ | 要 |
| Apple Pencil 設定 | 1 | CacheExtra `yhHcB0iH0d1XzPO/CFd3ow`。M5 は純正表示済み | 要 |
| アクションボタン設定 | 1 | CacheExtra `cT44WE1EohiwRzhsZ8xEsw`。iPhone 専用ハードのため表示のみと警告 | 要 |
| 内部ストレージ表示 | 1 | CacheExtra `LBJfwOEzExRxzlAnSuI7eg`（InternalBuild）。Apple Intelligence 競合ガード付き | 要 |
| Clock UI | 3 | Feature Flags 経路で認可範囲外 | 不要 |
| 衝突 SOS | 1 | CacheExtra `HCzWusHQwZDea6nNhaKndw`。iPad では表示のみの可能性を明示 | 要 |
| タップでスリープ解除 | 1 | CacheExtra `yZf3GTRMGTuwSV/lD7Cagw`。iPad は純正対応 | 要 |
| Apple Intelligence | 1 | CacheExtra 3 キー。SiriHub / Audio Intelligence / Personal Translator / Internal 競合ガード付き | 要 |
| 横向き Face ID | 3 | キーが公開されていない。iPad は純正対応 | 不要 |
| 旧写真 UI | 3 | iOS 18 ベータ期の Feature Flags 機能で 27.3 では使えない | 不要 |
| iPad アプリ対応 | 1 | CacheExtra `9MZ5AdH43csAUajl/dU+IQ` = [1, 2]。iPad では実質無関係 | 要 |
| 開発者モード＆Metal HUD | 1/2 | 内部インストールフラグ（ガード付き）＋全体設定 `MetalForceHudEnabled`。開発者モード自体は純正設定で有効化可と案内 | 要 |
| Camera Control | 1 | CacheExtra `CwvKxM2cEogD3p+HYgaW0Q`＋`oOV1jhJbdV3AddkcCg0AEA`。iPhone 専用ハードのため表示のみと警告 | 要 |
| 睡眠時無呼吸 | 1 | CacheData スロット `e0HV2blYUDBk/MsMEQACNA`。Watch / iPhone 前提 | 要 |
| Find My Friend（KH/A） | 3 | キーが公開されておらず韓国版地域偽装とみられるため、日本版ガードで実装しない | 不要 |
| 通話録音の挨拶無効化 | 3 | Misaka26 自体が未実装。iPad は通話録音の対象外 | 不要 |
| カスタムパス編集 | 2 | 到達可能なコンテナ範囲内の任意ファイル置換画面。範囲外の任意パスは利用不可と明示 | 要 |

### Nugget

| 機能名 | 分類 | 実装方法 | 実機確認 |
|---|---|---|---|
| PosterBoard（アニメーション壁紙・記述子） | 2 | 既存の PosterBoard 画面（.tendies 適用、記述子管理、リセット）。動画からの新規生成は行わない | 要 |
| ステータスバー編集 | 2 | `statusBarOverrides` 構造体を自前定義して編集。クイック操作（VPN アイコン非表示、Wi-Fi／セルラー電波の本数・dBm 数値表示）＋キャリア名・時刻・日付・電池詳細・アイコン表示。表示だけの上書きで実際の接続・電波は変わらない。バックアップ・差分・ロールバック付き | 要 |
| SpringBoard オプション | 2/3 | 到達可能な全体設定で代替できる項目は実装。Managed Preferences 専用分は利用不可と理由表示 | 要 |
| 内部オプション | 2/3 | Metal HUD・診断系など到達可能な項目は実装。Managed Preferences 専用分は利用不可と理由表示。強制 RTL 等の危険項目は提供しない | 要 |
| Liquid Glass 無効化 | 2/3 | 全体設定の細部トグル＋低電力描画で代替。Feature Flags 分は利用不可と理由表示 | 要 |
| デーモン無効化 | 3 | `/var/db/com.apple.xpc.launchd/disabled.plist`（root 所有）が必要で認可範囲外。ScreenTime 設定ファイル消去だけ分類2で実装 | 不要 |
| Dynamic Island | 1 | Misaka26 欄と同じ | 要 |
| iPhone で iPadOS 有効化 | 3 | iPhone 専用で CacheData 直接書換を伴う。iPad では不要かつ危険なため実装しない | 不要 |
| iPhone X ジェスチャ | 3 | iPhone SE 専用（サブタイプ 2436）。iPad では偽装しない | 不要 |
| 機種名変更 | 1 | ArtworkTraits＋機種名キー。空欄では書き込まない | 要 |
| 起動音 | 1 | Misaka26 欄と同じ | 要 |
| 充電上限 | 1 | Misaka26 欄と同じ | 要 |
| タップでスリープ解除 | 1 | Misaka26 欄と同じ | 要 |
| 衝突 SOS | 1 | Misaka26 欄と同じ | 要 |
| Stage Manager | 1 | Misaka26 欄と同じ | 要 |
| 壁紙パララックス無効化 | 1 | CacheExtra `UIParallaxCapability` = 0 | 要 |
| 地域制限解除 | 1（日本版はガード） | 既存の地域解除。日本版 J/A では Siri AI 劣化実例のため有効化を止め、候補でも純正値へ固定 | 要 |
| 地域15か国選択（1.2.0） | 1（危険項目解錠必須） | US LL / JP J / CN CH / HK ZP / TW TA / KR KH / GB B / DE D / FR FN / CA C / AU X / SG ZA / IN HN / VN VN / AE AE。RegionCode / RegionInfo / RegionInfoFromSysconfig のみ変更し規制モデルは触らない。日本版では強い警告＋確認アラート、純正へ戻す選択肢あり、差分プレビュー経由 | 要 |
| Apple Pencil / アクションボタン / カメラボタン設定表示 | 1 | Misaka26 欄と同じ。iPhone 専用分は警告付き | 要 |
| 内部ストレージ | 1 | Misaka26 欄と同じ | 要 |
| AOD | 1 | Misaka26 欄と同じ | 要 |
| EU Enabler | 3 | `/var/db/os_eligibility` と MobileAsset 配下が必要で認可範囲外。日本版では地域偽装ガードにも抵触 | 不要 |
| Feature Flags | 3 | `/var/preferences/FeatureFlags` が必要で認可範囲外 | 不要 |
| AI Enabler | 1/3 | Gestalt フラグ部分は分類1。eligibility 部分は `/var/db/eligibilityd` が必要で利用不可。M5 は純正対応 | 要 |
| 機種偽装 | 1 | ProductType ピッカー（iPad Pro M5 11/13インチ Wi-Fi／セルラー iPad17,1〜17,4、M4、M2）。危険項目解錠時のみ、Face ID / Wi-Fi 破損警告付き。セルラー偽装でもモデム／eSIM は増えずモバイル通信は使えない | 要 |
| CarPlay 強制有効化（追加要望） | 1（実験） | 標準=StarkCapability＋DeviceSupportsCarPlay2 スロット、強め=＋CacheExtra 3キー直接。2.0.2実機で設定→一般に CarPlay 項目出現（ページ空白）。2.1.0で強め2（Telephony系等10キー両書き）・診断拡張・接続手順案内を追加。車載機接続は実機未確認 | 要 |
| テンプレート（カスタム操作・ファイル編集） | 2 | プリセット適用＋JSON テンプレート取り込み（対象は到達可能な plist のみ、値型検証、差分プレビュー、バックアップ、ロールバック）。partial restore 形式は受け付けない | 要 |
| 監視モード有効化 | 2（危険） | 2.0.0で危険項目解錠＋二重確認＋変更前バックアップ＋復元導線付きで実装。アクティベーション無限ループ（403）の危険を明記し、MDM管理下では無効 | 要 |
| ファイルビューア（16進／SQLite／Mach-O、1.2.0） | 2 | 16進は先頭4MBまで表示・オフセットジャンプ付き。SQLite は複製経由の読み取り専用でテーブル→行（最大200行）。Mach-O は自前パーサ（fat/thin、セグメント・依存ライブラリ・rpath・UUID・platform/minOS/SDK・暗号化・install name・署名 identifier/Team ID/entitlements） | 要 |
| アーカイブ解凍（tar/gz/bz2/xz/deb/tgz、1.2.0） | 2 | システム libarchive の自前ラッパー（secure symlinks / nodotdot / 絶対パス遮断、事前に全エントリ名検証）。単体圧縮は1ファイル展開、deb は data.tar.* を data/ へ二段展開。Regitela（GPL-3.0）の方式を仕様参照 | 要 |
| 外部形式バックアップ復元（1.2.0） | 2 | IconTweak2（.tar）/ Apps Manager（.adbk）/ IconTweak フォルダを取り込み→プレビュー→確認→復元。通常コンテナ・App Group・LiveContainer ゲスト（isolateAppGroup 分岐）対応。復元前スナップショット＋ロールバック、保護 bundleID 拒否、除外パス、マージ方式。キーチェーンは復元しない | 要 |
| worse_query 生ツール（1.2.0） | 2 | 任意パスの認可取得・保持・解放、保持中一覧、フォルダ一覧、共有、ファイルブラウザ導線。危険パスへの書き込み認可は遮断して理由表示 | 要 |

### Gestalt+ 2.0.0 集大成（出典ツール別）

| 機能名 | 出典ツール | 実装状態 |
|---|---|---|
| MobileGestalt プリセット／キー編集／差分／復元 | Erosion・Erosion-CN・GestaltX・GestaltEdit・WorstGestalt | 実装済み（既存） |
| 地域15か国・地域コード単独編集 | Regitela・GestaltX | 実装済み（危険解錠＋日本版ガード） |
| 機種偽装・Face ID破損時の復旧導線 | GestaltX・WorstGestalt | 実装済み（純正復元／キャッシュ再構築） |
| ステータスバー編集 | Erosion-CN・WQFiles系 | 実装済み（既存） |
| PosterBoard 壁紙・着信音・レイアウト | Erosion・Terrain・Cardboard | 実装済み（既存） |
| オンライン壁紙カタログ | Terrain | 2.0.0で実装（公開API取得・DL・お気に入り） |
| コンテナ横断ファイルブラウザ | WQFiles・M7C10・Regitela | 実装済み（既存） |
| plist編集／16進／SQLite／Mach-O ビューア | WQFiles・Regitela・M7C10 | 実装済み（1.2.0）。16進・SQLiteのその場上書き編集は、対象アプリのデータ破損を避けるため未実装（閲覧のみ） |
| アーカイブ解凍（tar/gz/bz2/xz/deb） | Regitela | 実装済み（1.2.0） |
| 外部形式バックアップ復元 | Regitela | 実装済み（1.2.0） |
| Wi-Fiファイル共有 | WQFiles | 実装済み（既存） |
| キャッシュ掃除 | WQFiles・Cardboard | 実装済み（既存） |
| 容量分析・大きいファイル・重複検出 | Cardboard・WQFiles | 2.0.0で実装（読み取りのみ） |
| ハッシュ計算 | Cardboard | 2.0.0で実装 |
| Tweakプロファイル（保存・差分・切替・書き出し） | Cardboard・GestaltX | 2.0.0で実装（差分確認＋ロールバック付き書き込み） |
| 端末診断（容量・電池・温度・経路・App Group判定） | Cardboard・M7C10・Erosion | 2.0.0で実装 |
| PureKFD リポジトリ閲覧 | Cardboard | 2.0.0で閲覧のみ実装（実行は27.3 Beta 1で効かない操作が多いため利用不可表示） |
| 代替アイコン切替 | Cardboard | 2.0.0で実装（署名次第） |
| 起動画像・アプリ通知音の差し替え | GestaltX | 2.0.0で実装（コンテナ内キャッシュ対象、原本バックアップ＋復元。ペアリング捕捉は未対応と明示） |
| 監視モード切替 | Regitela | 2.0.0で実装（危険解錠＋二重確認＋変更前バックアップ＋復元、MDM管理下は無効、アクティベーション無限ループ警告） |
| カスタム解像度 | Cardboard | 利用不可（bootloop危険・実益なし、理由をUI表示） |
| 通話録音トーン無効化 | Regitela | 利用不可（iPad対象外） |
| AirLift 常駐 | M7C10 | 利用不可（AppNext側の役割。ペアリング互換テンプレートは実装済み） |
| ダイヤラー／触覚 | 各ツール | 画面は維持、iPadでは実効なしと明示 |
| Share Extension 経由の取り込み | GestaltX | App ID節約のため拡張は追加せず、各画面のファイル取り込みで代替 |
| Shortcuts（App Intents）アクション | WQFiles・M7C10 | 未実装（自動実行で書き込み系を走らせるのは安全機構と両立しないため見送り） |
| .3105 パッチ形式の取り込み | M7C10 | 未実装（任意ファイル置換の配布形式。署名・ハッシュ検証の基盤なしでは危険なため見送り） |
| bad_query バックエンド | WorstGestalt | 未実装（27.3 Beta 1 では worse_query＋hotd0g で足りる。将来の保険候補） |
| 動画からの壁紙生成 | GestaltX | 未実装（.tendies 取り込みとオンラインカタログで代替） |
| Apple Watch 制御 | GestaltEdit | 利用不可（iPad は Watch とペアリングできない） |
| カーネル Unlock（darksword） | Regitela | 対象外（M5・27.3 Beta 1 非対応） |
| MobileHouseArrest 経路 | M7C10 | 利用不可（専用 Bundle ID＋プロファイル署名が必須で通常署名では使えない） |

ライセンス: Erosion／Erosion-CN／GestaltX／GestaltEdit／M7C10／Regitela／WQFiles／
Cardboard は GPL-3.0（出典明記）。WorstGestalt は公開ソースの仕様参照。
Terrain はライセンス不明のため仕様参照のみ。Misaka26（閉源）・Nugget（AGPL-3.0）は
コードを写さず仕様参照で自前実装。WorkTweaks は中核非公開のため対象外、
KAMUI・Gester は 27.3 Beta 1 未対応のため対象外。

## ビルド

GitHub Actions（xcode-27）で未署名 IPA をビルドし、Release に添付します。
artifact に大きな IPA は保存しません。バージョンはセマンティックバージョニングで、
IPA 内部バージョンと表示を一致させます（2.0.0 / build 50）。

日本語文字列は、既存画面の xcstrings / JaStrings 欠落 0 件を検証し、
新規画面は日本語リテラルで書いて表示に英語・中国語が残らない形にしています。
