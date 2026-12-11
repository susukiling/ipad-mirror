# iPad Mirror（試作 v0）

iPadの画面全体を、同じWi-Fi内のPCのブラウザに映すアプリの試作品です。
映像はLANの外に出ません。録画もされません。

```
iPad (Broadcast Upload Extension)
  ReplayKitで画面全体を取得 → 1280pxに縮小 → JPEG化 → HTTP POST 約10fps
        ↓ 同じWi-Fi
受信PC: receiver/server.py（Python標準ライブラリのみ）
        ↓ MJPEGストリーム
ブラウザ: http://localhost:8787/?key=XXXXXX（全画面表示つき）
```

## まず受信側を動かす（Mac不要）

受信に使うPCで:

```bash
python3 receiver/server.py   # Windowsは py receiver\server.py
```

表示された `http://localhost:8787/?key=...` をそのPCのブラウザで開きます。
Windowsのファイアウォール確認が出たら「プライベートネットワーク」を許可してください。

## iPadアプリ側

- `ios/MirrorApp` … 接続先（受信PCのIP・ポート・キー）を保存し、画面共有を開始するアプリ
- `ios/BroadcastExtension` … ReplayKitで画面全体を受け取り、JPEGを送る拡張機能
- `ios/project.yml` … XcodeGen用。`xcodegen generate` で `.xcodeproj` を生成
- `.github/workflows/build-ios.yml` … GitHubのMacでコンパイル確認だけ行う（署名なし）

使う前に、Bundle ID（`com.example.ipadmirror`）とApp Group
（`group.com.example.ipadmirror`）を自分のものに変えてください。
登場箇所: `ios/project.yml`、両方の `.entitlements`、`ios/Shared/SharedConfig.swift`。

## Macがない場合のインストール方法

コンパイル確認はGitHub ActionsのmacOSランナーでできますが、
**実機iPadへのインストールには署名が必要**で、ここが壁になります。

| 方法 | 費用 | 備考 |
|---|---|---|
| **AltStore Classic / SideStore + 無料Apple ID** | **無料** | GitHub Actionsで作った未署名IPAを、自分のApple IDで再署名して入れる。7日ごとに更新が必要、サイドロードは3アプリまで。初期設定にWindows/Mac/LinuxのPCがいる |
| Apple Developer Program + TestFlight（CIでビルド＆アップロード） | 年99米ドル | Mac不要で完結。7日更新なし |
| Macを借りる／クラウドMacでXcodeから実機インストール | レンタル料 | 無料Apple IDだと7日で期限切れ |
| Mac mini等を買う | 本体価格 | 開発を続けるなら最終的に一番楽 |

無料ルートの流れ:

1. GitHub Actions（公開リポジトリなら無料）が未署名IPAをビルドする
2. AltStore Classic（初期設定はWindows/MacのAltServer）か
   SideStore（初期設定はPC、以降はiPad単体で更新）を入れる
3. IPAをAltStore/SideStoreで開き、無料Apple IDで再署名してインストール
   （拡張機能を残すか聞かれたら「残す」を選ぶ）
4. 7日以内に更新（リフレッシュ）する。忘れるとアプリが開かなくなる

## v0の制限（次にやること）

- 音声なし、約10fps、JPEGなので文字は少しにじむ
  → 次はH.264（VideoToolbox）+ WebSocket + ブラウザ側WebCodecsで30fps・低遅延化
- 接続先はIP手入力 → 次はQRコード読み取り
- DRM付き動画は映らない（iOSの仕様）
- 別の端末からiPadを操作することはできない（iOSの仕様）
