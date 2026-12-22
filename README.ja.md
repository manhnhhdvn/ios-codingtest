# Widget Layout

[English](README.md) | [日本語](README.ja.md) | [Tiếng Việt](README.vi.md)

画面サイズに応じた正方形のキャンバスにウィジェットを配置する SwiftUI アプリです。パレットから色をドラッグして領域を埋め、分割、再配分できます。iOS 17 以降に対応しています。

[実際の操作動画 (MP4)](docs/demo.mp4)。16.5 秒の動画は native UI テストの画面録画から切り出したものです。

## 主な機能

- ドラッグ中の配置候補の表示、範囲外での指離しによる取り消し、入れ子の等分割、同じ色の再利用。
- 配置済みの色を長押しすると、各ウィジェットに削除ボタンが表示されます。X で削除し、色の本体や背景をタップすると操作を終了します。
- 画面に応じたキャンバス、50 pt の色選択部品、色が多い場合の表示切り替え。
- 英語、ベトナム語、日本語への対応、アクセシビリティ用ラベル、Dynamic Type、Reduce Motion の対応。

## 設計構成

アプリは MVVM と 3 つの native Xcode 動的 framework target を使用します。Domain は純粋なレイアウトモデルと履歴、Configuration はパレットの定義、Presentation は座標計算、状態管理、SwiftUI の描画を担当します。

```text
WidgetLayout -> WidgetPresentation
WidgetLayout -> WidgetConfiguration
WidgetLayout -> WidgetDomain
WidgetPresentation -> WidgetConfiguration
WidgetPresentation -> WidgetDomain
WidgetConfiguration -> WidgetDomain
```

モデル、アルゴリズム、操作、拡張方針の詳細は [レイアウト設計](docs/design.md) を参照してください。

## 実行とテスト

Xcode と iOS 17 以降の Simulator を導入した macOS を使用してください。手元での検証には Xcode 27.2 を使用しました。アプリは外部の Swift ライブラリに依存しません。実装一式は `develop` にあります。

```sh
git clone --branch develop https://github.com/manhnhhdvn/ios-codingtest.git
cd ios-codingtest
xcrun simctl list devices available
SIMULATOR_ID="<simulator UUID>"

xcodebuild build -project WidgetLayout.xcodeproj -scheme WidgetLayout \
  -configuration Debug \
  -destination "platform=iOS Simulator,id=$SIMULATOR_ID" \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO

xcodebuild test -project WidgetLayout.xcodeproj -scheme WidgetLayout \
  -configuration Debug \
  -destination "platform=iOS Simulator,id=$SIMULATOR_ID" \
  -parallel-testing-enabled NO \
  -only-testing:WidgetDomainTests \
  -only-testing:WidgetConfigurationTests \
  -only-testing:WidgetPresentationTests \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO

xcodebuild test -project WidgetLayout.xcodeproj -scheme WidgetLayout \
  -configuration Debug \
  -destination "platform=iOS Simulator,id=$SIMULATOR_ID" \
  -parallel-testing-enabled NO
```

絞り込みを行うコマンドはアプリを host として framework の単体テスト 47 件を実行します。共有 scheme `WidgetLayout` 全体では native テスト 55 件 (単体 47 件、UI 8 件) を実行します。iOS 17.4 の iPhone 15 Simulator で両方の実行が成功しました。

## CI と archive

- [CI workflow](.github/workflows/ci.yml) は、同じリポジトリ内で `develop` から `main` への PR を開いたときに framework の単体テストと Debug Simulator アプリのビルドを実行します。
- [Archive workflow](.github/workflows/archive.yml) は、その PR が merge された後に iOS 実機用の未署名 Release archive を作成して検証し、圧縮済み成果物を 1 日保持します。

手元では同等の処理が成功しました。GitHub 上の workflow 実行、成果物の送信、`main` への最終統合は保留中です。[CI と archive の手順](docs/ci.md) および任意で実行できる [offline Secrets Manager mock](tools/mock-secrets/README.md) を参照してください。
