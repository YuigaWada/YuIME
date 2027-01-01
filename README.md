# YuIME

個人用のmacOS 向けの日本語 IME

<table>
  <tr>
    <td width="50%"><img src="Resources/demos/river.gif" alt="川に架かる橋" width="100%"></td>
    <td width="50%"><img src="Resources/demos/meal.gif" alt="ご飯を食べるときに使う箸" width="100%"></td>
  </tr>
  <tr>
    <td width="50%"><img src="Resources/demos/convert.gif" alt="変換と確定" width="100%"></td>
    <td width="50%"><img src="Resources/demos/segment.gif" alt="部分変換" width="100%"></td>
  </tr>
  <tr>
    <td width="50%"><img src="Resources/demos/typo.gif" alt="打ち間違いの補正" width="100%"></td>
    <td width="50%"><img src="Resources/demos/latin.gif" alt="一時英字" width="100%"></td>
  </tr>
  <tr>
    <td width="50%"><img src="Resources/demos/emoji.gif" alt="絵文字" width="100%"></td>
    <td width="50%"><img src="Resources/demos/settings.gif" alt="候補ウィンドウの設定" width="100%"></td>
  </tr>
</table>

[MP4](Resources/demos/YuIME.mp4)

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

### 文節の区切りを変える

`Tab` を押すと文が文節に分かれます。候補ウィンドウの上部で、選択中の文節を確認できます。

| キー | 操作 |
| --- | --- |
| `Tab` / `Shift+Tab` | 次の文節／前の文節に移る |
| `←` / `→` | 変換中は前後の文節に移る。入力中はカーソルを 1 文字ずつ動かす |
| `Shift+←` / `Shift+→` | 選択中の文節の読みを 1 文字ずつ短くする／長くする |

### 打ち間違いの補正

`tyo` の `o` を打ち忘れても、`tyっとしたたいぽ` のまま「ちょっとしたタイポ」に変換できます。

### 日本語の途中に英単語を挟む

`Shift` を押しながら英字を打つと、その文字から一時的に半角英字を入力できます。小文字で始めるには、`Shift` を単独で短く押すか、`Control+;` を押します。

たとえば「この」に続けて `Shift` を短く押し、`git` → `Tab` → `de` と入力すると「このgitで」になります。

| キー | 操作 |
| --- | --- |
| `Tab` | そのまま日本語入力に戻る |
| `Space` | 半角スペースを入れて日本語入力に戻る |
| `Enter` | 文全体を確定する |
| `Esc` | 入力中の英字を取り消す |

### 絵文字

日本語入力中も英字入力中も、Slack と同じ形式で絵文字を入力できます。`:smile:` は 😄 に、`:+1:` は 👍 に変わります。

## 候補ウィンドウの設定

初回起動時に `~/.config/yui/config.json` が作成されます。ファイルを編集して保存すると、変更がすぐに反映されます。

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
