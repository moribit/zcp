# ZCP 1.0.1 — ビルドせずに使用する

GitHub Releases: https://github.com/moribit/zcp/releases/tag/1.0.1

Zig、Python、Node.js、外部GUIライブラリのインストールは不要です。
信頼できるLAN内で使用してください。転送は暗号化・認証されません。

## macOS（Apple Silicon / Intel共通・macOS 12以降）

デスクトップ版: zcp-desktop-1.0.1-macos-universal.zip
展開して ZCP.app をダブルクリックしてください。Applicationsへのコピーも可能です。
CLI版: zcp-cli-1.0.1-macos-universal.tar.gz
展開先で ./zcp --version または ./zcp --help を実行してください。

## Windows（Windows 10以降）

通常のIntel/AMD端末は windows-x86_64、ARM端末は windows-arm64 を選択します。
デスクトップ版のZIPをすべて展開して zcp-desktop.exe をダブルクリックしてください。
CLI版のZIPを展開し、PowerShellで .\zcp.exe --help を実行してください。
管理者権限や追加ランタイムのインストールは不要です。

## Linux

Intel/AMDはlinux-x86_64、ARM64はlinux-arm64のCLIアーカイブを展開してください。
./zcp --help で利用できます。muslを静的リンクしており、追加の共有ライブラリは不要です。
./zcp gui でブラウザーGUIも利用できます。Linuxネイティブ画面は未対応です。

## 送受信

デスクトップ版は起動時にDownloadsで受信を開始します。
画面から保存先、送信ファイル、検出した端末、並列接続数を選択できます。
ホスト名・OSが取得できる端末では、それらも一覧に表示します。
デスクトップの画面を閉じると送受信を中断して終了します。
1.0から更新する際は、Windowsの旧ZCPやCLI受信もすべて終了してから起動してください。
同じポートを他の受信処理が使っている場合、1.0.1は受信を開始せずエラーを表示します。

CLI受信: ./zcp receive --output /path/to/received
CLI送信: ./zcp send 192.168.1.10:9000 /path/to/file
CLI検出: ./zcp scan
機械可読の検出結果: ./zcp scan --json
ブラウザーGUI: ./zcp gui （表示されたローカルURLを開く）
Windowsの場合、./zcp を .\zcp.exe に読み替えてください。

自動検出は同じ転送ポートのIPv4 LAN内が対象です。
受信側のTCP/UDP 9000をファイアウォールで許可してください。
カスタムポートの場合は両側に --port 9100 などを指定してください。
検出できない場合も転送先アドレスを直接入力できます。

## 配布物の確認と初回起動

SHA256SUMSに各アーカイブのチェックサムを掲載しています。
macOSはad-hoc署名済みですが、Developer ID署名・Apple公証はありません。
Windowsも出版社によるコード署名はありません。
そのためダウンロード経路やOSの設定によって、初回起動時にGatekeeperやSmartScreenの
確認・ブロックが表示される場合があります。警告のない起動を保証する配布物ではありません。
OSのセキュリティ機能を無効にするインストーラーや起動スクリプトは含みません。
