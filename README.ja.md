# Widget Layout

[English](README.md) | [日本語](README.ja.md) | [Tiếng Việt](README.vi.md)

iOS 17 以降で、画面サイズに応じたウィジェット配置を実現する SwiftUI の概念実証 (PoC) アプリです。下部の色パレットから中央の正方形に色をドラッグすると、ウィジェットが作成されます。最初のウィジェットはキャンバス全体を占め、その後のドロップによって利用可能な領域が分割または再配分されます。ドラッグ中に配置の変化を事前表示でき、同じ色を何度でも使用できます。

[実際の操作動画 (MP4)](docs/demo.mp4) は、native UI テストの画面録画から連続した一部分を切り出したものです。不透明な配置候補の拡大、範囲外での指離しによる配置候補の取り消し、兄弟要素のサイズ変更、青色を 2 回使った最終的な 6 つのウィジェット配置を確認できます。

## 実行とテスト

実装一式は `develop` にあり、`main` への統合は保留中です。Xcode と iOS 17 以降の Simulator runtime を導入した macOS を使用してください。Swift package の tools version は 5.9 です。アプリと iOS native テストは Apple SDK とリポジトリ内の Swift package 製品だけを使用し、外部の Swift ライブラリには依存しません。手元での検証には Xcode 27.2 を使用しました。

```sh
git clone --branch develop https://github.com/manhnhhdvn/ios-codingtest.git
cd ios-codingtest
```

Xcode で `WidgetLayout.xcodeproj` を開き、共有 scheme の `WidgetLayout` と iPhone または iPad の Simulator を選びます。Cmd+R でアプリを実行し、Cmd+U で native UI テストを実行できます。

リポジトリ直下で使用可能な Simulator を一覧表示し、対応する iOS Simulator の UUID を入力します。以下のコマンドは Debug アプリのビルド、各 module の単体テスト、アプリの UI テストを個別に実行します。

```sh
xcrun simctl list devices available
SIMULATOR_ID="<simulator UUID>"

xcodebuild build -project WidgetLayout.xcodeproj -scheme WidgetLayout \
  -configuration Debug \
  -destination "platform=iOS Simulator,id=$SIMULATOR_ID" \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO

(
  cd WidgetModules
  xcodebuild test -scheme WidgetModules-Package \
    -destination "platform=iOS Simulator,id=$SIMULATOR_ID" \
    -parallel-testing-enabled NO
)

xcodebuild test -project WidgetLayout.xcodeproj -scheme WidgetLayout \
  -configuration Debug \
  -destination "platform=iOS Simulator,id=$SIMULATOR_ID" \
  -parallel-testing-enabled NO
```

Package の scheme では 3 つの module にまたがる 36 件の単体テストを実行します。アプリの scheme では 5 件の XCUITest を実行します。両方の scheme で iOS の native Simulator を使用します。

## 設計構成

最初の単一画面の設計には Model-View で十分でした。しかし、レイアウト、ジェスチャの状態、パレットの座標計算、描画を View に集約すると、それぞれの責務を独立してテストしにくくなります。MVVM では純粋なレイアウトモデルを維持し、機能の状態管理を観測可能な ViewModel に移します。リポジトリ内の Swift Package Manager の target によって module 間の依存関係を明確に制約し、アプリの target なしで単体テストを実行できます。

| Module または target | 責務 |
| --- | --- |
| `WidgetLayout` (app) | アプリのライフサイクルと、パレット設定を渡す機能の組み立て。 |
| `WidgetDomain` | 不変のウィジェット値、分割木、純粋なドロップ処理と矩形計算、メモリ内の履歴。 |
| `WidgetConfiguration` | 順序付きパレット項目、安定した色 ID、言語別の文字列 key と既定名。 |
| `WidgetPresentation` | キャンバスの座標計算、レイアウトやドラッグ操作を扱う観測可能な単一の ViewModel、独立した SwiftUI の画面部品、言語別の文字列資源。 |

[WidgetModules/Package.swift](WidgetModules/Package.swift) の manifest には 3 つのライブラリ製品が定義されています。依存の方向は明示的です。

```text
WidgetLayout -> WidgetPresentation
WidgetLayout -> WidgetConfiguration
WidgetLayout -> WidgetDomain
WidgetPresentation -> WidgetConfiguration
WidgetPresentation -> WidgetDomain
WidgetConfiguration -> WidgetDomain
```

アプリは Debug の UI テストで独自の色の値を作るために `WidgetDomain` を import します。Domain 自体は標準の framework にのみ依存します。Presentation は Domain が公開する値型と操作 API を利用します。分割木の構造、ジェスチャのセッション、座標計算、描画の詳細はそれぞれの責務を持つ module 内部に留めています。`WidgetCanvasView(configuration:)` が機能を外部から利用するための公開 API です。

アプリを単一の module にまとめれば構築は簡単になりますが、リポジトリ内の package では各層にコンパイル時の境界と独立したテストを設けられます。repository、独立した use case、DI container を備えた完全な Clean Architecture は、情報源や大規模な共通処理を持つ機能で有用です。この PoC には永続化層や通信を伴う情報取得元がないため、具体的な値型と initializer による依存の注入で十分です。

## Q1. レイアウトの表現

`WidgetLayout` は順序付きの再帰木を Optional として保持します。葉には UUID と取得済みの `WidgetColor` の値を持つ不変の `Widget` が格納されます。分割要素は軸を持ち、その軸に沿って領域を等分する 2 つ以上の子要素で構成されます。水平の分割は左から右に、垂直の分割は上から下に子要素を並べます。隣接する階層の分割軸は互いに異なります。

矩形を並べた平坦な配列は、タイル間の関係を保持しないため、入れ子構造のサイズ変更が困難です。二分木は階層を表現しやすい一方、均等な二分割を繰り返しても均等な三分割にはなりません。順序を持つ多分木では関係を明示的に保持でき、3 つ目の兄弟要素も空間を等しく分け合えます。同じ分割要素に子を挿入すると、既存の兄弟要素とその子孫もサイズを変更できます。任意の重なりや、領域を分割しない配置は設計の対象外です。

```text
horizontal
  blue
  vertical
    pink
    horizontal
      orange
      blue
      lime
    yellow
```

根とその子孫は値型です。矩形、ジェスチャの状態、識別子の生成は木の外部で管理されます。[レイアウト module の PR](https://github.com/manhnhhdvn/ios-codingtest/pull/2) を参照してください。

## Q2. 矩形の計算

`frames(in:)` は与えられたキャンバスの矩形を、各分割要素の軸に沿って再帰的に等分します。各境界は親の幅または高さに対する比率で算出し、最後の境界は親の最大座標に一致します。各葉から表示順にウィジェットと対応する矩形を得られます。正規化された単位正方形と実際のキャンバスの矩形は同じアルゴリズムで処理します。

有効な矩形は内部が重ならず、隙間なくキャンバス全体を覆います。角の丸みは表示上の効果であり、分割領域には影響しません。木が空の場合、矩形の範囲が無効な場合、または数値で表現できない場合は矩形を返しません。分割によって領域が消失したり、均等に表現できなくなったりした場合は、計算結果全体が無効になります。相対的な数値精度は `1e-9` 以内で検証します。`WidgetGeometry.isRepresentable(_:)` によって Domain と Presentation は同じ範囲の検証処理を共有します。

## Q3. 純粋なドロップ処理

`dropping(_:at:)` は呼び出し元が UUID を指定したウィジェットと、両軸が閉区間 [0, 1] にあるキャンバス内の正規化座標を受け取ります。元のレイアウトは変更せず、新しいレイアウトを返します。

- 最初の有効なドロップはキャンバス全体を占めます。有限でない座標、範囲外の座標、重複した ID の場合は元のレイアウトを返します。
- 対象は指定座標を含む既存の葉です。共有境界は次の兄弟要素に属し、外側の最大端は範囲に含まれます。
- 対象の葉の幅と高さに対する相対距離から、最も近い辺を選びます。最小値との差が `1e-12` 以内の場合は下、末尾側 (trailing)、上、先頭側 (leading) の順に選びます。
- 対象の直近の親が選ばれた軸を持つ場合、新しいウィジェットを同じ分割要素の対象の前または後ろに挿入します。それ以外の場合は対象の葉を、元の葉と新しいウィジェットという 2 つの子を持つ分割要素に置き換えます。
- 結果のいずれかの葉がキャンバスの幅または高さの 1/12 より小さくなる場合、挿入全体を拒否します (許容誤差 `1e-9`)。これにより既存の入れ子のウィジェットが小さくなりすぎることも防ぎます。

`CanvasMetrics` は、まず実際のキャンバスの両端を含む範囲内にあるかを確認し、その範囲内の座標だけを正規化し、丸め誤差による値のはみ出しを [0, 1] 内に収めます。これにより純粋な処理の厳密な座標条件を保てます。ViewModel はさらに、実際のキャンバスで矩形を表現できない配置案を拒否します。

## Q4. アプリと操作

正方形のキャンバスは safe area 内で使用可能な幅と、下部のパレットより上に残る高さに合わせて配置されます。配置とドラッグ開始位置の判定には同じ座標計算結果を使用します。既定のパレットには Sky Blue、Hot Pink、Bright Yellow、Lime Green、Vibrant Orange が含まれ、直径 50 pt の円と画面に応じた間隔で表示されます。全項目を同時に表示できない場合は 44 pt の前後移動ボタンで、全項目に順番にアクセスできます。パレットが空の場合はパレット用の空間が解放され、キャンバスを拡大できる場合があります。操作部品が収まらないほど領域が狭い場合は、十分な空間ができるまでパレットを非表示にします。

`CanvasViewModel` は iOS 17 の Observation を使用し、確定済みの履歴とアクティブな単一のドラッグセッションを管理します。native のドラッグ認識処理によって開始時の色の設定値と新しい UUID を取得します。ViewModel は純粋なドロップ処理によって確定済みの snapshot から各事前表示を導出します。事前表示が拒否された場合は確定済みのレイアウトに戻し、浮いた直径 50 pt の円を表示対象とします。ドラッグ終了時には最終位置と現在の座標計算結果を使って再計算し、受理された場合は同じ UUID の要素をすぐに確定状態に移します。キャンバス外で指を離しても確定済みのレイアウトは保持されます。token を照合することで、取り消された操作や以前のイベントが後続のセッションを変更することを防ぎます。

操作中の図形、配置候補のタイル、確定済みのタイルは単一の描画用 collection 内の同じ項目です。浮いた円から角半径 36 pt のタイルへの丸みの変化、配置先の移動、兄弟要素のサイズ変更などの幾何学的な変化は約 0.2 秒の animation で表現します。拡大や元に戻る動きの途中でもウィジェットは不透明のままで、配置が確定するまではキャンバスが空のときの挨拶表示が背後に残ります。操作中の影は黒の不透明度 50%、半径 10、垂直方向の offset 2 pt です。浮いた図形の位置は指の動きに直接追従し、Reduce Motion が有効な場合は配置時の動きを無効にします。

挨拶表示は Dynamic Type に対応し、狭い領域ではコンパクトな配置や`ScrollView` による表示に切り替わります。パレットとタイルのラベルには言語別のアクセシビリティ用文字列を使用し、支援機能からパレットの色を選ぶ場合も同じ処理でキャンバス中央に配置します。native のジェスチャ、画面に応じたキャンバス、動きの実装については [キャンバスの PR](https://github.com/manhnhhdvn/ios-codingtest/pull/8) を参照してください。

## パレットと言語の拡張

`PaletteConfiguration.standard` は順序付きの既定リストです。色は安定した ID と 3 つの `UInt8` 型 RGB 成分を持ちます。各項目には名前の key と英語の代替名を設定します。項目の追加、並べ替え、置き換えをしても、ドロップ先の選択や描画処理を変更する必要はありません。重複した ID の場合は最初の項目だけを保持します。

例えば、機能の組み立てを行う composition root で新しい設定を注入します。

```swift
import WidgetDomain
import WidgetConfiguration
import WidgetPresentation

let purple = PaletteEntry(
    color: WidgetColor(id: "purple", red: 128, green: 64, blue: 255),
    nameKey: "palette.purple",
    fallbackName: "Purple"
)
let palette = PaletteConfiguration(entries: PaletteConfiguration.standard.entries + [purple])
WidgetCanvasView(configuration: palette)
```

既定の開発言語と代替言語は英語です。ベトナム語と日本語の文字列資源も `WidgetPresentation` の package bundle に含まれています。UI は OS の言語設定に従い、`AppStrings` は `Bundle.module` を使用して文字列を取得します。新しい項目を翻訳するには言語別の文字列資源に `palette.purple` を追加します。UI の翻訳が存在しない場合は同梱の英語文字列を使い、パレット項目の翻訳が存在しない場合は設定済みの代替名を使います。UI とアクセシビリティ用のラベルは同じ文字列資源を共有します。ウィジェットのラベルには、翻訳された色名を埋め込む `%@` が 1 つ含まれます。

新しい対応言語を追加する場合は `.lproj` の文字列資源用ディレクトリ、ホストアプリの対応言語 metadata、同梱資源テストと archive 検証の更新も必要です。[多言語対応の PR](https://github.com/manhnhhdvn/ios-codingtest/pull/9) を参照してください。

## 履歴と今後の拡張

`LayoutHistory.current` が唯一の確定済みレイアウトです。履歴は過去の snapshot を最大 50 件保持し、undo、redo、取り消し可能な空のレイアウトへのリセットを提供します。受理された配置は 1 回だけ確定されます。事前表示、取り消し、拒否、状態が変わらない操作では redo を含めて履歴が保持されます。undo 後に新しい変更を確定すると redo 履歴が消去されます。各 snapshot はウィジェットの ID と取得済みの RGB 値を保持します。ViewModel はこれらの操作を公開し、履歴をたどる前にアクティブなセッションを取り消します。履歴操作ができない場合も取り消しを行います。[履歴 API](https://github.com/manhnhhdvn/ios-codingtest/pull/4) は将来の操作部品の追加に対応できる状態です。現在の UI にはパレットとキャンバスの操作だけがあります。

確定済みウィジェットの削除や移動は、不要な分割の解消と構造の正規化の規則を明示した新しい純粋な Domain 操作として追加し、結果の snapshot を履歴に確定できます。永続化が必要になった場合は、版を管理する木とウィジェット値の表現をアプリの境界で decode し、検証できます。履歴の保持方針と書き込みの保証は、その機能と合わせて設計できます。この PoC の履歴はメモリ内に保持されます。

## CI と未署名 archive

機能と文書の PR は `develop` を対象とします。`develop` から `main` への最終統合 PR では、以下の 2 つの GitHub Actions workflow を利用します。どちらも PR の head と base がこのリポジトリに属することを条件とし、標準の `macos-26` 実行環境 1 台で job の制限時間を 15 分に設定しています。checkout 用の認証情報は後続の step に残さず、イベントが指定した正確な commit を checkout して検証します。

| Workflow | 実行条件と目的 |
| --- | --- |
| [iOS CI](.github/workflows/ci.yml) | 統合 PR を開いたときに、使用可能な iPhone Simulator を動的に選び、PR の head SHA で package の native 単体テストと未署名の Debug Simulator アプリのビルドを実行します。native UI テストは手元での QA で別途実行します。 |
| [iOS unsigned archive](.github/workflows/archive.yml) | 統合 PR が正常に merge されて閉じられたときに、merge commit SHA で実機用の未署名 Release archive を作成して検証と圧縮を行い、結果の ZIP だけを送信します。 |

push、`develop` への機能 PR、PR の同期や再開によってこれらの job は開始されません。merge せずに閉じた PR でも archive の job は実行されません。失敗時は再実行を許可する前に手元で原因を調査します。実行環境のキャッシュや CI テストの成果物は保存しません。

Archive は署名を無効にした一般的な iOS 実機向けの設定で作成します。検証では想定されたアプリのファイルと識別子、arm64 構成、iOS の Mach-O platform と最低対応版、署名素材や Debug 専用の試験用 marker が含まれないこと、同梱された英語、ベトナム語、日本語の文字列資源が実装上の値と完全に一致することを確認します。作成予定の成果物に非公開のビルド path を残さないように、任意の dSYM は生成しません。検証済みの archive のみを圧縮し、ZIP の上限は 50 MB、成果物の保持期間は 1 日です。未署名 archive はビルドと package 化の工程を示します。実機への配布には別途許可された署名、export の処理が必要です。署名済み IPA の生成や App Store への配信は行いません。

現在の GitHub の方針では public リポジトリの標準 GitHub-hosted runner の計算資源は無料です。成果物の保存には別枠 (現在の GitHub Free は 500 MB) があり、GitHub Packages と共有されます。最終 workflow の実行を許可する前に残りの保存容量と課金上限を確認します。public リポジトリの成果物には、検証済みのアプリ archive とその標準 metadata のみを含めます。[GitHub-hosted runner](https://docs.github.com/en/actions/reference/runners/github-hosted-runners)、[GitHub Actions の課金](https://docs.github.com/en/billing/concepts/product-billing/github-actions)、[利用枠](https://docs.github.com/en/billing/reference/product-usage-included) を参照してください。

### 未署名 archive を手元で再現

macOS のリポジトリ直下で、workflow と同じ archive および検証設定を使用します。標準ライブラリによる検証 script には Python 3 が必要で、OS のコマンドライン機能を利用します。出力は checkout の外部にある一時ディレクトリに作成します。

```sh
ARCHIVE_DIR="$(mktemp -d)"

xcodebuild archive \
  -project WidgetLayout.xcodeproj \
  -scheme WidgetLayout \
  -configuration Release \
  -destination 'generic/platform=iOS' \
  -archivePath "$ARCHIVE_DIR/WidgetLayout.xcarchive" \
  -derivedDataPath "$ARCHIVE_DIR/archive-derived-data" \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" DEVELOPMENT_TEAM="" \
  DEBUG_INFORMATION_FORMAT=dwarf STRIP_INSTALLED_PRODUCT=YES

python3 .github/scripts/prepare_archive.py \
  "$ARCHIVE_DIR/WidgetLayout.xcarchive" \
  "$ARCHIVE_DIR/WidgetLayout.xcarchive.zip"

printf '%s\n' "$ARCHIVE_DIR/WidgetLayout.xcarchive.zip"
```

想定外の archive ファイル、無効な実機用 binary、署名済みまたは情報が一致しないアプリ、誤った文字列資源、上限を超えた出力がある場合、検証は失敗します。この手元でのコマンドではファイルの送信は行いません。

## 署名素材の取得用 offline mock

任意で実行できる [Secrets Manager の mock テスト](tools/mock-secrets/README.md) では Boto3 と Moto を利用して、実行時に生成した dummy の JSON secret を取得する処理と、対象が存在しない場合の処理を実証します。独立した Python 環境で動作し、テスト時の実際の通信を遮断します。本物の AWS 認証情報や署名素材は使いません。アプリ、Swift package、GitHub 上の workflow は、このテスト例に依存しません。Python 3.12 を使用した macOS でのテストを検証済みであり、手元で実行するための Windows PowerShell の設定手順も含まれています。

## 検証と対象範囲

Native の単体テストは Domain 16 件 (レイアウトと履歴)、Configuration 2 件 (パレット metadata と項目の重複)、Presentation 18 件 (座標計算とパレットの表示切り替え、ドラッグ状態、同梱された言語別の文字列、公開 API による module の組み立て) で構成されています。5 件の native UI テストは、6 つの入れ子ウィジェットの配置と範囲外での指離し、横向きへの回転、素早い指離しと事前表示の取り消し、ベトナム語での 29 色パレットの表示範囲の切り替え、日本語でのアプリ起動とドラッグを実行します。拡張パレットを有効にする起動引数は Debug のビルドにのみ含まれます。

以下は merge 済みの実装を対象に、手元で独立して検証した結果です。Package の単体テストとアプリの UI テストの件数は、それぞれ別のテスト実行の結果です。

| 検証項目 | 環境と結果 | 関連 PR |
| --- | --- | --- |
| Module の単体テストと native UI テスト | iPhone SE (第3世代)、iOS 17.0 で単体テスト 36/36 件と UI テスト 5/5 件が成功しました。 | [#9](https://github.com/manhnhhdvn/ios-codingtest/pull/9) |
| Module の単体テストと native UI テスト | iPad (A16)、iPadOS 27.2 で単体テスト 36/36 件と UI テスト 5/5 件が成功しました。 | [#9](https://github.com/manhnhhdvn/ios-codingtest/pull/9) |
| アプリのビルドと動き | Simulator 用の Debug と Release ビルドが成功しました。Native ジェスチャの録画で、不透明な図形の拡大と縮小、兄弟要素の再配置、素早い配置確定への移行を確認しました。 | [#8](https://github.com/manhnhhdvn/ios-codingtest/pull/8), [#9](https://github.com/manhnhhdvn/ios-codingtest/pull/9) |
| CI workflow | 手元での package テスト (36/36 件)、未署名 Debug Simulator ビルド、workflow の lint と実行条件の検証が成功しました。 | [#10](https://github.com/manhnhhdvn/ios-codingtest/pull/10) |
| Archive workflow | 実際の未署名 Release 実機用 archive、metadata、文字列資源の検証、圧縮、異常時の検証が手元で成功しました。圧縮済み archive は約 90 KB でした。 | [#11](https://github.com/manhnhhdvn/ios-codingtest/pull/11) |
| Offline mock | macOS の Python 3.12 で、単体テスト 2/2 件と環境の分離検証が成功しました。 | [#12](https://github.com/manhnhhdvn/ios-codingtest/pull/12) |

GitHub 上の CI と成果物の送信は未検証です。両方の workflow はまだ実行されておらず、`main` への最終統合は保留中です。実機へのアプリ導入、署名付き export と配布、VoiceOver、Reduce Motion、複数の指による操作の中断に関する網羅的な手動テスト、Windows での mock 実行は未検証です。

## AI を活用した開発

Manh Nguyen が本プロジェクトを主導し、要件を整理したうえで、設計構成と操作性に関する判断を行い、review と検証の基準を定めました。AI の Planner、Developer、Reviewer、QA は個別のセッションで協力し、Secretary が引き継ぎを調整しました。Review と QA は別々に実施し、各候補 commit の正確な SHA に対応する所見と検証の証跡を記録しました。

動作実績のある先行版を技術的な基準とし、リポジトリの最初の状態から、目的を絞った段階的な PR 履歴を再構成しました。各候補は統合前に独立した review と適切な QA を通過しています。PR のコメントでは、Manh Nguyen の個人 GitHub account を通じて各 AI の役割による所見と証跡を報告しています。確認の独立性は、別個の AI セッションとそれぞれの証跡によるものです。
