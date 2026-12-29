# OC FanCurve

[한국어](README.md) · [English](README.en.md) · **日本語**

温度に合わせてMacBookのファンをなめらかに調整するメニューバーアプリ。macOS標準より早く、積極的に冷やします。

- 一瞬の温度上昇は無視し、上げるときは素早く、下げるときはゆっくり動きます。
- モード: 標準 (macOS)、静音、バランス、冷却、最大
- アプリを終了するとファン制御をmacOSに戻します。
- 日本語、英語、韓国語に対応し、システムの言語に従います。

> **13インチM1 MacBook Pro (MacBookPro17,1)、macOS 27でのみ確認しています。** 他の機種では動作しない場合があります。
> ファンを直接制御するツールです。自己責任でご使用ください。

## インストール

    curl -fsSL https://raw.githubusercontent.com/jshsakura/oc-fancurve/main/scripts/get.sh | bash

ファンを制御するデーモンのインストール時に、管理者パスワードを求めます。
Appleの公証を受けていないため、ブラウザでダウンロードしたzipはmacOSにブロックされる場合があります。

アンインストール:

    curl -fsSL https://raw.githubusercontent.com/jshsakura/oc-fancurve/main/scripts/uninstall.sh | bash

## アップデート

1日に1回GitHubのリリースを確認します。新しいバージョンがあると、パネルの左下にボタンが表示されます。
パスワードが必要なのは、デーモンが変わったときだけです。

## 安全対策

- アプリを終了するとすぐに、異常終了した場合は約15秒でファンをmacOSに戻します。
- スリープ時、デーモンの停止時、センサーエラー時も同様です。
- 目標回転数はSMCが示す最小から最大の範囲を超えません。

開発については[韓国語のREADME](README.md)をご覧ください。
