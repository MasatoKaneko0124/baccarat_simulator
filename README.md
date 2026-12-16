# Baccarat Lab

Flutter Web製のバカラ戦略シミュレーターです。8デッキの有限シュー、標準バカラの3枚目ルール、マーチンゲール戦略を使い、指定したシードから結果を再現できます。

基本戦略はプレイヤー固定マーチンゲールです。4連敗後にStage 2、8連敗後にStage 3へ進むとき、およびStage 2/3で勝ったときに卓を移動して新しいシューを始めます。Stage 1で勝ったときは同じ卓・シューを続け、タイではステップを維持します。

## 起動と検証

```sh
flutter pub get
flutter run -d chrome
flutter analyze
flutter test
flutter build web --release --base-href /baccarat_simulator/
```

## 主な機能

- 資金目標・損失上限・ベット先・ステージ移動・卓移動を設定して複数セッションを実行
- カジノ手順プリセット、バーン、カットカード、コミッションを編集
- 同じマスターシードを使った条件比較、進捗表示、キャンセル
- 到達率・破産率・期待収支・信頼区間・収支分布・詳細CSVを表示
- 条件のブラウザー保存とURL共有

乱数は `xoshiro128**/fy-v1`（`rngAlgorithmVersion = 1`）とFisher–Yatesシャッフルで生成します。再現性を保つため、アルゴリズムを変更する場合はバージョンを更新してください。

GitHub Pages: https://masatokaneko0124.github.io/baccarat_simulator/
