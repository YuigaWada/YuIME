# YuIME

個人用のmacOS 向けの日本語 IME

| 入力中 | 変換中 |
| --- | --- |
| ![「はし」の変換候補](Resources/preview-typing.png) | ![「橋」を選択したところ](Resources/preview.png) |

## ビルドとインストール

```sh
brew install zstd
make test
make
make install
```

## 使い方

### 変換と確定

入力中は変換候補を最大 5 件表示します。`Space` を押すと変換が始まり、候補が 1 ページに最大 9 件ずつ表示されます。

| キー | 操作 |
| --- | --- |
| `Space` / `↓` | 変換を始める。変換中は次の候補に移る |
| `↑` | 変換を始める。変換中は前の候補に移る |
| `Enter` | 入力内容を確定する |
| `1`〜`9` | 変換中は番号で候補を選び、文全体を確定する。入力中は数字を入力する |
| `Esc` | 変換中は元の読みに戻す。入力中は入力を取り消す |
| `Shift+Space` | 半角スペースを入れる。変換中は候補を確定してから挿入する |
| `Control+Shift+R` | 直前に確定した文を再変換する |
| `Control+Fn+Delete` | 選択中の候補を学習履歴から削除する |

再変換は、確定した文がカーソルまたは未確定の文字列の直前にあり、アプリがその範囲の置換に対応している場合に使えます。

### 部分変換で範囲を調整する

![「今日はいい天気」の「いい」だけを選択](Resources/preview-segment.png)

入力中や変換中に `Tab` を押すと、辞書の単語ごとに変換範囲を移動できます。`Space` で選択中の候補だけを切り替え、`Enter` で全体を確定します。

「いい」だけを選んで「良い」に変えると、ほかの部分はそのまま残ります。辞書の区切りが合わないときは、`Shift+←` で「きょう」を「きょ」「き」と読み1文字まで縮められます。

| キー | 操作 |
| --- | --- |
| `Tab` / `Shift+Tab` | 次の範囲／前の範囲に移る |
| `←` / `→` | 変換中は前後の範囲に移る。入力中はカーソルを 1 文字ずつ動かす |
| `Shift+←` / `Shift+→` | 選択範囲の右端を読み 1 文字ずつ左／右に動かす |

### 打ち間違いの補正

`tyo` の `o` を打ち忘れても、`tyっとしたたいぽ` のまま「ちょっとしたタイポ」に変換できます。

![「tyっとしたたいぽ」の変換候補に「ちょっとしたタイポ」と表示](Resources/preview-typo.png)

### 日本語の途中に英単語を挟む

![「この」に続けて「git」を入力中の ABC 表示](Resources/preview-latin.png)

`Shift` を押しながら英字を打つと、その文字から一時的に半角英字を入力できます。小文字で始めるには、`Shift` を単独で短く押すか、`Control+;` を押します。

たとえば「この」に続けて `Shift` を短く押し、`git` → `Tab` → `de` と入力すると「このgitで」になります。

| キー | 操作 |
| --- | --- |
| `Tab` | そのまま日本語入力に戻る |
| `Space` | 半角スペースを入れて日本語入力に戻る |
| `Enter` | 文全体を確定する |
| `Esc` | 入力中の英字を取り消す |

### 絵文字

![「:smi」で始まる絵文字の候補](Resources/preview-emoji.png)

日本語入力中も英字入力中も、Slack と同じ形式で絵文字を入力できます。`:smile:` は 😄 に、`:+1:` は 👍 に変わります。

## 候補ウィンドウの設定

macOS の入力メニューから「YuIME の設定…」を開きます。変更は自動保存されます。右側のプレビューでは「入力中」と「Space 次の候補」で表示を試せます。

インストール前は `make` のあとに `.build/Yui.app/Contents/MacOS/Yui --settings` で設定画面だけを開けます。インストール済みの YuIME と同じ設定ファイルを使います。

![YuIME の設定画面](Resources/preview-settings.png)

| Neobrutalism（既定） | Standard | Classic |
| --- | --- | --- |
| ![黒枠と黄色の選択行](Resources/preview.png) | ![角丸のウィンドウと青い選択行](Resources/theme-standard.png) | ![白背景の候補一覧](Resources/theme-classic.png) |

「アイコン」の「画像を選択…」で候補欄のフッター、メニューバー、アプリの画像をまとめて変更できます。元画像は移動せずに保管してください。「ゆに戻す」でアイコンだけを初期化できます。

配布用ビルドには「ゆ」が入ります。`make install` 時とアイコンの変更時に、この Mac の設定を適用したコピーを署名して登録します。メニューバーに古い画像が残る場合は、入力ソースを切り替え、必要に応じて再ログインしてください。

初回起動時に [同梱の既定値](Resources/config.json) から `~/.config/yui/config.json` が作成されます。ファイルを編集して保存すると、変更がすぐに反映されます。

```json
{
  "theme": "Neobrutalism",
  "compact": true,
  "scale": 0.8,
  "numbers": true,
  "appearance": "light",
  "icon": "default",
  "hints": false
}
```

| 項目 | 設定内容 |
| --- | --- |
| `theme` | 上の 3 種類からテーマを選択 |
| `compact` | `true` で行の高さを抑える |
| `scale` | ウィンドウの表示倍率（`0.5`〜`2.0`） |
| `numbers` | `true` で候補に番号を表示 |
| `appearance` | `system`（macOS に合わせる）、`light`、`dark` から選択。Classic は常に白背景 |
| `icon` | `"default"` で「ゆ」。画像は絶対パスまたは `~/` から始まるパスで指定。読めない場合は「ゆ」を表示 |
| `hints` | `true` で一部の同音語の意味やかなの種類を表示（Classic を除く） |

## 変換

- モデル：zenz-v3.5-xsmall（GGUF Q8_0）
- 推論エンジン：ZenzInfer v0.1.0

## ライセンス

- zenz-v3.5-xsmall-gguf（Miwa-Keita）：CC BY-SA 4.0
- ZenzInfer：MIT
- Mozc（辞書・接続データ・ローマ字テーブル）：BSD 3-Clause
  - IPAdic・沖縄辞書の収録データには、それぞれの利用条件が適用されます。
- Zstandard：BSD 3-Clause
- iamcal/emoji-data（絵文字の短縮名）：MIT
