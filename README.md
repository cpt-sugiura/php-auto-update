# PHP 自動更新

Rocky Linux 8 / Remi SCL 用。プロジェクト内の `ops/php-auto-update/` 等にディレクトリごと配置し Git 管理する。サーバー上の任意の作業ディレクトリから root で配布する。Git の作業ツリーを systemd から直接実行しない。

## 環境設定

`php-auto-update.conf.example` は公開用サンプル。コピーして作成した `php-auto-update.conf` を編集する。実設定は `.gitignore` に登録済み。設定は Bash として root 権限で読み込まれるため、信頼できる内容だけを使用する。

| 設定 | 内容 |
|---|---|
| PHP_LINK | 使用中の PHP CLI のパス |
| APACHE_CONF | 対象 VirtualHost の設定ファイル |
| APP_DIR | 通知用 Laravel アプリケーションのディレクトリ（例: `/var/www/example.com`） |
| ARTISAN_NOTIFY_COMMAND | `--msg` を受け付ける独自 Artisan 通知コマンド（例: `example:slack-notify`。Laravel 標準コマンドではない） |
| HOSTS | HTTPS ヘルスチェック対象のホスト名（例: `example.com`、`staging.example.com`） |
| HEALTH_PATH | HTTP 200 を返す PHP アプリケーションのパス（例: `/health`） |
| MAX_AGE | 最終正常実行からの許容経過秒数 |

実環境のドメインや通知設定を公開リポジトリにコミットしないこと。通知用 Artisan コマンドは別途用意する必要がある。

## 導入

```bash
cp php-auto-update.conf.example php-auto-update.conf
vim php-auto-update.conf
sudo ./check.sh pre
sudo ./install.sh
sudo ./check.sh post
```

インストールは既存の同名ファイルを上書きする。設定変更はリポジトリ側で行う。既存 dnf-automatic は変更しない。タイマー有効化により期限経過分が即時実行される可能性がある。保守時間帯に導入する。

## 実行確認

```bash
sudo systemctl start php-auto-update.service
sudo journalctl -u php-auto-update.service -n 100 --no-pager
sudo systemctl start php-auto-update-monitor.service
sudo journalctl -u php-auto-update-monitor.service -n 100 --no-pager
sudo cat /var/lib/php-auto-update/last_success
```

start は実際の RPM 更新を行う。更新があれば FPM を明示的に再起動するため短時間の停止があり得る。RPM 自身も再起動する場合がある。自動ロールバックなし。初回正常実行前は監視が警告することがある。

## 配置先

- common.sh → /usr/local/lib/php-auto-update/common.sh
- php-auto-update*.sh → /usr/local/sbin/ (更新・監視の2本)
- php-auto-update.conf → /etc/php-auto-update.conf
- systemd/* → /etc/systemd/system/
- 状態 → /var/lib/php-auto-update/ (Git管理外)

## 停止

```bash
sudo systemctl disable --now php-auto-update.timer php-auto-update-monitor.timer
```

実行中の更新は強制停止しない。journal と systemctl status で終了を確認する。

## 制約

CLI の RPM と virtual.conf の明示的な FCGI SetHandler が同一の Remi 系統であることを前提とする。Apache の任意の設定構文を解析するものではない。別構成へ変更した場合は判定処理を見直す。DNF は依存 RPM も更新し得る。既存 DNF と時間をずらすが排他は DNF 自身のロックに依存する。監視は最終成功・系統・タイマー・FPM の確認であり、更新候補の滞留を独立に照会するものではない。Slack は PHP/Artisan に依存する。サーバー全体の停止は外部監視が必要。HTTP 200 は全機能の正常性を保証しない。

## 検証範囲

配布元では Bash 構文検査のみ実施。実機での systemd・DNF・Slack 動作は未検証。check.sh pre/post は RPM 更新を実行しない。

## Git からの更新

```bash
git pull --ff-only
sudo ./check.sh pre
sudo ./install.sh
sudo ./check.sh post
```

実設定は Git 管理外なので pull で上書きされない。新しい設定項目が追加された場合はサンプルと比較して追記する。インストール済み設定は `/etc/php-auto-update.conf` に mode 0600 で配布する。変更は作業ツリー側で行い再インストールする。以前の版で実設定を追跡していた場合は、公開前に `git rm --cached php-auto-update.conf` で追跡を解除する（過去の履歴は消えない）。

事前検証は Artisan の help を実行して通知コマンドの存在を確認するが、実際の Slack 送信は行わない。

サンプル設定は必須の配布ファイルであり、必ず Git に追加する。実設定は追加しない。check.sh はサンプルの存在と構文を確認し、Git 作業ツリー内では実設定が追跡されていないことと ignore 設定も確認する。サンプルは実行時の代替設定として読み込まない。
