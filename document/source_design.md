# Kaisen ソースコード設計書

Godot 3.6 ／ ver0.1.1 ／ `fb7488d` に作業中の敵データ分離を反映 ／ 本体31本・テストと生成ツール18本

**画面が行動を選び、試合側が結果を確定し、各端末は自分から見える結果を描く。** ソロでは端末内、オンラインでは専用サーバーに試合の全データがある。どちらも同じ `match.gd` で進行する。

[構成図・処理フロー集をPDFで開く（全5ページ）](source_diagrams.pdf)

![入力からターン確定、参加者別の画面更新までの往復](source_overview.svg)

[Godotのシーンとノード](#godotのシーンとノード) ・ [ファイル構成](#ファイル構成) ・ [変更箇所](#変更箇所) ・ [起動と画面](#起動と画面) ・ [ターン処理](#ターン処理) ・ [データ構造](#データ構造) ・ [通信と保存](#通信と保存) ・ [本体一覧](#本体一覧) ・ [画像生成](#画像生成) ・ [テスト一覧](#テスト一覧)

操作は[マニュアル](manual.md)、遊び方の設計は[ゲーム仕様書](design.md)、敵の一覧は[敵図鑑](bestiary.md)を参照。本書は実装に沿って記述する。図の矢印はデータの流れを示す。

## Godotのシーンとノード

**シーンとは、ひとつの親を起点に、ゲームの部品を木の形に組み合わせたもの。** 個々の部品を「ノード」、一番上のノードを「ルート」と呼ぶ。シーンの単位は自由で、ゲーム画面全体をひとつにまとめることも、何度も登場するキャラクターだけをひとつにまとめることもできる。

Kaisenでは、メニュー、対戦、結果の3画面を **同じ `main.tscn`** で表示する。表示を切り替える場所は [main.gd](../scripts/main.gd) の `_draw()`。例えば試合が終わると、`state.finished` を見て `menu.draw_results()` を呼ぶ。画面が変わっても `DeepRelay` とその子の `Session` は残る。

### 起動時に読む3種類のファイル

| ファイル | 何を決めるか | Kaisenで確認する箇所 |
|---|---|---|
| [project.godot](../project.godot) | プロジェクト全体の設定。起動するシーン、画面サイズ、描画方式など | `run/main_scene="res://scripts/loading.tscn"` が出発点。ロード画面が画像を作り終えると `main.tscn` に切り替わる |
| [main.tscn](../main.tscn) | シーンをテキストで保存したファイル。ノードの種類、名前、親子関係、初期値、参照先などを記録する | `DeepRelay` という名前の `Control` を作り、`main.gd` を取り付ける |
| [scripts/main.gd](../scripts/main.gd) | Godotの言語「GDScript」で書いた処理。`extends` はどのクラスの機能を引き継ぐかを指定する | `extends Control` で画面部品の機能を引き継ぎ、初期化、入力、描画を実装する |

`res://` は `project.godot` のあるプロジェクトの先頭を表す。例えば `res://scripts/main.gd` はこのリポジトリの `scripts/main.gd` を指す。`user://` はGodotがアプリごとに用意する書き込み用の保存先で、Kaisenでは `user://player.cfg` にプレイヤー設定を保存する。

### main.tscn を上から読む

```ini
[gd_scene load_steps=2 format=2]

[ext_resource path="res://scripts/main.gd" type="Script" id=1]

[node name="DeepRelay" type="Control"]
anchor_right = 1.0
anchor_bottom = 1.0
script = ExtResource( 1 )
```

1. `[gd_scene]` はシーンのヘッダー。`format` は保存形式の版、`load_steps` は読み込み工程数の目安。この例では外部スクリプト1件とシーン自体で2になる。
2. `[ext_resource]` は外部ファイルの参照を宣言する。ここでは `main.gd` にこのファイル内で使う番号 `1` を付ける。
3. `[node]` はノード1個の定義。`name` が名前、`type` が型。ここでは親を示す `parent` がないので、`DeepRelay` がルートになる。`Control` は位置やサイズを持つUI用のノード。
4. `anchor_right` と `anchor_bottom` の `1.0` は右端と下端の基準を親領域の100%の位置に置く初期設定。通常起動では `_ready()` で両方を0に戻し、以降は `_layout_screen()` が画面に合わせて大きさを調整する。
5. `script = ExtResource( 1 )` が、手順2で宣言したスクリプトをこのノードに取り付ける。これで `main.gd` 内の `self` は `DeepRelay` 自身を指す。

### エディターで開くとノードが1個しかない理由

Godotは実行中のノードの親子関係を `SceneTree`（シーンツリー）で管理する。Kaisenの通常起動では、保存済みのルートに `main.gd` が子を追加する。次の図は主要部分の抜粋で、角括弧内は型、`board_view` などはコード上の変数名を示す。

```text
main.tscn に保存した構成
DeepRelay [Control]  ← main.gd

通常起動後の構成
DeepRelay [Control]
├─ Session [Node]                  接続と試合進行を管理
├─ board_view [Control]            盤面の表示範囲を制限
│  ├─ tilemap [TileMap]            床・壁をマス単位で配置
│  └─ overlay [Node2D]             人物・敵・物資などを重ねて描画
├─ popup_layer [Control]           選択候補などを前面に描画
├─ chat_panel [Panel]              チャット欄
│  ├─ chat_field [LineEdit]        文字入力
│  └─ [Label / Button]             見出し・文字数・送信など
├─ [CanvasLayer]                   独立した描画レイヤー
│  └─ monochrome_filter [ColorRect] モノクロ表示用のフィルター
└─ [LineEdit] × 4                  名前・接続先・招待コード・階数
```

実物を確認するにはGodotエディターで `main.tscn` を開き、F5で実行して、シーンドックを「リモート（Remote）」に切り替える。盤面の子を追加するコードは `_create_map()` にある。専用サーバー起動では `Session` を追加した後に `_run_server()` へ進み、画面部品の作成を省く。

### ファイルを読み込む・実体を作る・ツリーに加える

[tests/shared_ui.gd](../tests/shared_ui.gd) では、通常起動時にGodotが行うシーンの生成と追加をテスト側で明示している。

```gdscript
ui = load("res://main.tscn").instance()
root.add_child(ui)
```

`load()` で読み込んだシーンデータを `PackedScene` と呼ぶ。Godot 3.6の `instance()` はそのデータからノード一式を作り、ルートを返す。`add_child()` は指定した親の下にそのノードを加える。同じシーンデータから複数の実体を作ることもできる。[Godot 3.6 公式資料・PackedScene](https://docs.godotengine.org/en/3.6/classes/class_packedscene.html)

一方、`main.gd` が `Session` を作るときは、クラスを直接読み込んで `new()` を使う。次は該当部分の抜粋。

```gdscript
const Session = preload("res://scripts/session.gd")

func _ready() -> void:
    session = Session.new()
    session.name = "Session"
    add_child(session)
```

`preload()` はスクリプトの読み込み時に参照先を読み込む。`Session` はクラスを指す定数、`session` はそこから作った実体を保持する変数、`"Session"` はツリー内の名前。この3つを区別すると参照先を追いやすい。

**ファイル構成図とノードのツリー図は何が違う？**　ファイル構成図はコードの役割と依存関係を示す。ツリー図に出るのは実行中のノードだけ。[session.gd](../scripts/session.gd) は `extends Node` なのでツリーに参加する。[match.gd](../scripts/match.gd) は `extends Reference` で、参照カウントで管理される試合データと処理のオブジェクト。Session が `match_game` として保持し、`advance(now)` を明示的に呼ぶ。個々の敵やプレイヤーも辞書で管理し、盤面にまとめて描画する。

### 誰がいつ関数を呼ぶか

| きっかけ | 関数 | このゲームでの処理 |
|---|---|---|
| ノードがツリーに入り、子の準備も整ったとき | Godot → `_ready()` | 画面部品の生成や通知の接続。通常はノードごとに初回の1回 |
| キーやマウスなどの入力時 | Godot → `_input(event)` | 操作を分類して移動やボタン処理へ渡す |
| 毎フレーム | Godot → `_process(delta)` | `main.gd` は配置調整と再描画の要求、`session.gd` は接続とターン進行の確認。`delta` は前フレームからの経過秒数 |
| 描画が必要になったとき | Godot → `_draw()` | 現在の状態を描く。Godot 3.6の `update()` は再描画を予約する |
| 試合の状態が届いたとき | Session のシグナル → `main._snapshot(data)` | 表示用の `state` を更新する。呼び出し先は `connect()` で指定する |

**1フレームと1ターンの違い**　入力を待っている間もフレームは進み、残り時間の表示は変わる。試合のターンは `match._turn_over(now)` が条件を満たしたときに解決される。Godotが自動で呼ぶ関数の詳細は [Node](https://docs.godotengine.org/en/3.6/classes/class_node.html) と [CanvasItem](https://docs.godotengine.org/en/3.6/classes/class_canvasitem.html) を参照。

### シグナルの追い方

シグナルは、ある処理が起きたことをほかのオブジェクトへ知らせる仕組み。例えば `_snapshot()` がどこから呼ばれるかを調べるときは、関数名に加えてシグナル名でも検索する。

```text
session.gd   signal snapshot_received(data)                         通知を定義
main.gd      session.connect("snapshot_received", self, "_snapshot") 受信先を登録
session.gd   emit_signal("snapshot_received", data)                  データを通知
main.gd      _snapshot(data) → state = data                         表示状態を更新
```

オンラインでは、サーバーから端末までの送信をRPC（別の端末の関数を呼ぶ仕組み）が担当する。端末の `_receive_state(data)` から画面への受け渡しにシグナルを使う。ソロでは同じシグナルへ端末内の試合結果を直接渡す。詳細は[通信と保存](#通信と保存)を参照。

## ファイル構成

[![ソースコード構成図](diagrams/structure.svg)](diagrams/structure.svg)

## 変更箇所

| やりたいこと | 最初に読む場所 | 併せて確認する場所 |
|---|---|---|
| キーやタッチボタンを追加 | `input_handler.action`、`hud_renderer.draw_buttons` | `main._input` と `_on_button` で同じ処理に合流させる |
| 新しい行動を追加 | `match.submit` の許可リストと型検査、`_apply` の分岐 | `main._choose`、CPUも使うなら `cpu_ai.choose`。結果表示は `floor_view` |
| 斜め移動や通行条件を変更 | `dungeon.can_step`、`match.move_player` | `main._step`、自動移動の `_plan_route`、CPUの経路、`tests/diagonal.gd` |
| 装備や成長を調整 | `catalog` の定義・計算式、`player_stats` | `match._gain_xp`、`grow`、`hud_renderer` の比較表示 |
| 敵の効果を変更 | `enemy_data.ENEMIES` の `ability` を特定し、`enemy_rules` で効果番号を検索 | 説明文と発動処理は別管理。出現階は `enemy_data` と `bestiary.spawn_table`、初期値は `catalog.enemy` |
| 試合設定を追加 | `menu_renderer` → `main._on_button` → `session` | ソロの引数、オンラインのホスト判定・ロビー配信、`match.begin` を揃える |
| 画面に値を追加 | `match.floor_view` で誰に見せるか決める | `main._snapshot` → 盤面なら `board_renderer`、情報欄なら `hud_renderer` |
| 絵を差し替える | プレイヤーは `player_pixels`、敵は `enemy_data` の `art` に応じて `enemy_designs`、`enemy_pixels`、`enemy_art` | [画像生成](#画像生成)の生成先と `pixel_art` の読み込みキーを確認 |

## 起動と画面

[![起動と画面遷移](diagrams/startup.svg)](diagrams/startup.svg)

[project.godot](../project.godot) の `run/main_scene` は [loading.tscn](../scripts/loading.tscn)。[loading.gd](../scripts/loading.gd) が進み具合のバーを表示しながらプレイヤーと敵の画像を少しずつ作り、`UiDraw` ごと [main.tscn](../main.tscn) に渡して切り替える。`--relay-server` 指定時は画像を作らず、すぐに切り替える。`main.tscn` のシーンファイルにあるノードはルートの `DeepRelay`（Control）だけ。子ノードや描画部品は `main.gd` の `_ready()` からコードで組み立てる。

1. `Session.new()` を子ノードに追加する。Session は接続イベントを監視し、毎フレーム `_process()` で試合の進行条件を調べる。
2. `--relay-server` 指定時は `_run_server()` → `host_server()` で待ち受け、ここで画面初期化を終える。
3. 通常起動ではプロフィールの読み込み、4種類のシグナル接続、モバイルまたは `--touch` の判定を行う。メニュー用の見本マップ、画像、TileMap、入力欄などを作る。
4. `main._draw()` が以下の条件で描画先を選ぶ。メニューから結果まで同じシーンを使う。

| 判定順 | 画面 | 次の遷移 |
|---|---|---|
| `state.empty()` | `menu.draw_menu`。接続状態やロビーは `session.mode` と `lobby` から読む | 試合開始時の `snapshot_received` で `state` が入る |
| `state.finished` | `menu.draw_results` | `return_after_match` でソロはメニュー、オンラインはロビーへ |
| その他 | `_draw_game`。盤面、能力値、操作ボタン、装備や成長の選択画面 | 次のスナップショットで更新。退出などの `changed` で `_session_changed` が状態を消す |

**ボタンの仕組み**　描画のたびに `actions` をクリアし、`ui_draw.button` が表示位置と操作名を登録する。`input_handler.button_at` が押された場所を操作名に変え、`main._on_button` が処理する。この `actions` は画面の当たり判定用。試合で実行する行動は別の辞書 `action` に入る。

## ターン処理

[![1ターンの処理フロー](diagrams/turn.svg)](diagrams/turn.svg)

### 例　Lキーで右へ1歩進む

[![操作から描画まで](diagrams/move.svg)](diagrams/move.svg)

| 順 | 呼び出し | その時点で決まること |
|---|---|---|
| 1 | `main._input` → `InputHandler.action` → `_step` | 通常移動時は `KEY_L` を右方向に変換。成長選択中なら能力値を選ぶ |
| 2 | `_step` → `_choose` | 現在地が (4,3) で右が空き床なら `{"kind":"move","pos":Vector2(5,3)}` を作る。敵がいれば向きを変えて `think` を送る |
| 3 | `session.send_action` → `match.submit` | 試合番号、ターン、手番内の送信順などを検査。受理した時点では `inputs[slot]` に予定が入るだけ |
| 4 | `session._process` → `match.advance` → `_resolve` → `_apply` → `move_player` | 実行時の壁・敵・他プレイヤー・拘束・出口封鎖を確認。移動が成立すると位置を更新し、罠などを処理 |
| 5 | `session._publish_state` → `match.floor_view` → `main._snapshot` | 自分用の結果を受け取る。盤面は確定した位置と向きから歩行を描く |

クリック移動でも送るのは毎回1歩分。`_plan_route` は既知の罠を避け、経路がなければ罠を含めて再探索する。`_send_walk_step` が次の1歩を送信し、`_snapshot` が到達状況を確認する。被弾や階移動などで経路を破棄する。

### いつターンを確定するか

`_turn_over(now)` は期限に達すれば確定する。早期確定には開始から500ms以上経過し、`decisions()` が全員分 true になる必要がある。人間が全員切断中のときは再接続の時間を確保するため期限まで待つ。

- CPU、HPが0以下の人、切断中の人は待ち合わせの対象外。ほかの人は行動決定済みかつ未配分ポイントが0で完了。
- 同じターン中は、より大きい `sequence` で選び直せる。`think` は前の選択を取り消し、未決定に戻す。期限まで選び直さなければ待機扱い。
- 行動の受理と成功は別の判定。先に動いた相手が射程を外れたり、`enemy_rules.intercept` が状態異常で行動を止めたりする。

### advance の実行順

1. **開始処理**　残った成長ポイントをランダム配分。演出情報をリセットし、幽霊・効果の期限、ターン開始時効果、SP回復、拘束を処理する。
2. **CPUの選択**　生存CPUの行動を先にすべて決め、人間と同じ `inputs` に入れる。CPUは参加プレイヤーの一種。フロアの敵とは処理が異なる。
3. **プレイヤー行動**　`order` 順に `_resolve`。移動先の人が別のマスへ移動予定なら先にその人を解決できる。`resolved` で二重実行を防ぐ。正面からの入れ替わりや待機者との交換も `move_player` が担当する。
4. **勝利判定**　最上階の出口へ移動できた時点で `winner` と `finished` を設定し、残りの処理を打ち切る。通常階は出口で `stairs` を選ぶ。どちらも生存する門番が出口を塞ぐ。
5. **敵と回復**　`_enemy_phase` が生存者のいる階・区画ごとに1回 `enemy_rules.phase` を実行。続いて20ターンごとのHP自然回復。生存者ゼロまたは上限到達なら勝者なしで終了する。
6. **次ターン**　`turn` を増やし、`rotation` の先頭を末尾に移す。AGIによる先制判定で `order` を作り直し、入力を消して期限を更新。終了時も進行時も Session が結果を配信する。

## データ構造

`Session._begin_match` が毎試合新しい `MatchGame` を作る。`begin` は1〜16名、8〜255階を受け付け、全階を一度に生成する。生成に失敗するとソロはメニューへ戻り、サーバーは準備状態を解除してロビーへ通知する。

| 所有者・キー | 中身と使い方 |
|---|---|
| `match.players[slot]` | プレイヤーの辞書。席番号 `id`、`cpu`、`floor`、`pos`、HP・SP、能力値、装備、`bag`、`effects`、探索履歴 `seen`、ログを保持 |
| `match.floors[floor][zone]` | 区画の辞書。床 `cells`、入口 `entry`、出口 `exit`、店 `shop`、敵 `enemies`、物資 `loot`、罠 `traps` などを保持 |
| `match.inputs[slot]` | 人間の入力は `sequence, action, decided`、CPUは `action`。送信順は Session で加算し、同じターンの同じ席で比較 |
| `match.number / turn / deadline` | 試合番号、1始まりのターン、ミリ秒単位の期限。1ターン5〜255秒、5秒刻み、既定30秒。上限ターンは `max(1200, 階数 × 150)` |
| `main.state` | `floor_view(slot, now)` が作る参加者別の辞書。本人の情報、相対残り時間 `milliseconds`、表示用の地形・登場人物・順位情報など |

**階と席の数え方**　内部の階と席は0始まり。画面の階は1始まり。`Dungeon.zone_index(slot, floor)` は1〜4Fなら席番号、5F以降なら0を返す。例えばP3の4Fは `floors[3][2]`、5Fは全員共通の `floors[4][0]`。5Fから落下した場合も着地先は本人の4Fになる。

### 行動辞書の契約

| `kind` | 追加キー | 意味 |
|---|---|---|
| `move` / `disarm` | `pos: Vector2` | 絶対座標。移動は隣接8方向、解除は上下左右。斜め移動は両脇とも床が必要 |
| `skill` | `dir: Vector2` | 8方向の単位ステップ。使用スキルは本人の `skill` から決まる |
| `attack` / `pickup` | `id: int` | 対象個体または物資のID。敵の種類番号 `kind` と個体IDは別 |
| `equip` / `drop` / `sell` / `craft` | `index: int`、`gear: String` | バッグ内の位置と装備IDを `_bag_holds` で照合 |
| `buy` / `heal` / `stairs` / `wait` / `think` | なし | 購入、回復、階段、待機、選択取り消し。成長とチャットは別経路 |

### 画面に渡す情報

- `cells` は探索済みの地形で、床が true、壁が false、未探索はキーなし。`visible` は今見えるマス。視界外でも既知の地形は残る。
- `actors` は視界内のプレイヤーと発見可能な敵。`npc` で敵を区別する。倒した敵は被弾演出用に一時的に残る。`players` は全員の進行状況で、内部の `match.players` より情報が少ない。
- `loot` と店は現在の視界、入口と出口は探索履歴、罠は発見条件と探索履歴に従う。`fields` には危険範囲や予告などが入る。表示漏れはまず `floor_view` の抽出条件を確認する。

## 通信と保存

[![オンライン通信のシーケンス](diagrams/online.svg)](diagrams/online.svg)

| 経路 | 処理 |
|---|---|
| ソロ | `menu → solo`。`start_solo` が席0を人間、残りをCPUにする。端末の Session が直接 `submit` を呼ぶ。アプリ復帰時には休止時間だけ期限を延長 |
| オンライン端末 | `menu → connecting → online`。`join` → `_connected` → `_request_join`。ロビーと対戦中はどちらも `online`。接続失敗や参加拒否でメニューへ戻る |
| 専用サーバー | `server`。ENet、既定UDP 24636。招待コードを確認し、接続IDを `_peer_slots` で席番号に変換。接続中で最小の席番号の人がロビー設定を変更できる。人間枠がすべて埋まり全員が準備完了で開始 |
| 切断と再参加 | ロビーでは席を解放。試合中は `absent` に記録し、席を保持する。招待コードと空いた元の席のトークンが一致すると復帰し、決定状況と本人用の状態を再送 |

オンラインの行動は `send_action` → サーバーの `_request_action` → `submit` の順。送信者の席はサーバーが接続IDから取得する。返信はクライアントの `_receive_*` を経由して、ソロと同じシグナルで画面に届く。

| Session のシグナル | main の受信先 | 更新する内容 |
|---|---|---|
| `changed` | `_session_changed` | メニューやロビーを更新し、以前の盤面と選択状態をクリア |
| `snapshot_received(data)` | `_snapshot` | 開始・ターン進行・再接続などで本人用の状態を置換し、演出の起点時刻を更新 |
| `decisions_received(turn, decided)` | `_decisions` | 同じターンなら各席の決定状況だけを更新。選んだ行動の中身は配らない |
| `chat_received(number, line)` | `_chat_received` | ログに追記。盤面全体を再送せず、進行中の演出や入力を保つ |

**保存範囲**　`user://player.cfg` の `player` 節に名前とキャラクターの文字列キー、`display` 節にモノクロ設定を保存する。読込時は `Catalog.CHARACTERS` からキーを引き直す。試合の盤面や再接続トークンはこのファイルに保存しない。

## 本体一覧

ファイル名から実装を開ける。関数名はソース内検索用。実行時に参照されるコードと、事前に画像データを作るコードを分けて掲載した。

### 起動・入力・接続　5本

| ファイル | 責務と主な入口 |
|---|---|
| [loading.gd](../scripts/loading.gd) | 最初に開くロード画面。`ui_draw.load_sprite` を小分けに呼び、終わったら `main.tscn` に切り替える |
| [main.gd](../scripts/main.gd) | ルートControl。`_ready` で部品を接続し、`_input` と `_on_button` で入力を振り分ける。`_snapshot` で受信し、`_draw` で画面を切り替える。自動歩行やカメラも管理 |
| [input_handler.gd](../scripts/input_handler.gd) | `action` で入力イベントを列挙型に分類。チャット・装備表示・生存状態で操作を制限。`button_at` は矩形判定、`is_tap` は350ms未満のタップ判定 |
| [session.gd](../scripts/session.gd) | 接続、席、ロビー、試合の寿命を管理するNode。`_begin_match` が試合を作り、`_process` で進行、`_publish_state` で個別配信 |
| [profile_store.gd](../scripts/profile_store.gd) | `read_profile` と `write_profile` でConfigFileを読み書き。未保存なら空辞書、未知のキャラならIDを−1にする |

### 試合とルール　9本

| ファイル | 責務と主な入口 |
|---|---|
| [match.gd](../scripts/match.gd) | 試合全体を保持。`begin`、`submit`、`advance`、`floor_view` がSessionとの接点。移動、対人戦、取引、成長、脱落、勝敗も担当 |
| [dungeon.gd](../scripts/dungeon.gd) | 56×32の地形と配置を生成。`generate_private` と `generate` で個人区画と共通階を作る。`route`、`visible`、`can_step` を経路・視界・移動判定で共有 |
| [catalog.gd](../scripts/catalog.gd) | 装備・罠・スキル・キャラクター等の定義と計算式。`reaches` は射程、`xp_to_next` は必要経験値、`enemy` は敵個体を生成 |
| [player_stats.gd](../scripts/player_stats.gd) | 装備や効果を含む実効値を算出。`max_hp`、`attack_power`、`defense`、`can_carry` などを試合処理とCPUが共用 |
| [player_skills.gd](../scripts/player_skills.gd) | `use` で使用条件を確認し、`HANDLERS` からスキル別処理を呼ぶ。各処理で成功時のSPを消費。`_strike_at` は敵と対人の攻撃処理を呼び分ける |
| [cpu_ai.gd](../scripts/cpu_ai.gd) | `choose` がCPU参加者の回復、戦闘、物資、出口への移動などを選び、行動辞書を返す。難易度9以上では `_expert` が階単位で高度な行動を判定 |
| [bestiary.gd](../scripts/bestiary.gd) | `info` で敵の定義を参照し、`is_boss` で門番を判定。`spawn_table` で階ごとの固定出現と抽選候補を取得 |
| [enemy_data.gd](../scripts/enemy_data.gd) | `ENEMIES` に敵255種の能力、出現階、報酬、使用する特殊効果番号と画像形式を格納 |
| [enemy_rules.gd](../scripts/enemy_rules.gd) | 試合と区画を引数に作成。`start_turn`、`intercept` でプレイヤーへの効果を処理し、`attack` で敵への攻撃、`phase → act` で敵の移動・攻撃・特殊能力や地形効果を処理 |

### 画面と演出　7本

| ファイル | 責務と主な入口 |
|---|---|
| [ui_theme.gd](../scripts/ui_theme.gd) | 色、フォント、マスの大きさ、ボタン寸法などの共通定数。盤面の1マスは48ピクセル |
| [ui_layout.gd](../scripts/ui_layout.gd) | `margins` で安全領域を反映。`board_origin`、`status_bounds`、`controls_bounds` 等で配置を計算 |
| [ui_draw.gd](../scripts/ui_draw.gd) | テーマを継承し、フォントと画像を保持。`load_sprite` でプレイヤーと敵の画像を1体ずつ作る。`begin` で描画先を設定し、`label`、`button`、`panel` などを各画面に提供 |
| [menu_renderer.gd](../scripts/menu_renderer.gd) | `draw_menu` が試合設定、席、キャラ選択、見本マップを描く。`draw_results` が結果を描く |
| [hud_renderer.gd](../scripts/hud_renderer.gd) | `draw_status`、`draw_messages`、`draw_turn`、`draw_standings`、`draw_buttons`、`draw_equipment` で能力、残り時間、メッセージと説明、行動順、操作、装備比較を表示。`hover_info` で対象情報を作る |
| [board_renderer.gd](../scripts/board_renderer.gd) | `draw_board` で地形に重ねるプレイヤー、敵、物資、経路、視界マスク、ミニマップ、被弾演出などを描く。ミニマップの地形画像は `update_minimap` がスナップショットごとに作り直す。地形のTileMap生成はmain側 |
| [actor_animation.gd](../scripts/actor_animation.gd) | `player_pose` と `enemy_pose` が行動と経過秒から表示フレームや移動量を返す。プレイヤー用 `Pose` の順序が生成画像と対応 |

### 画像の読込・生成・モデル　10本

| ファイル | 責務と主な入口 |
|---|---|
| [pixel_art.gd](../scripts/pixel_art.gd) | `build` が文字列の絵とパレットをテクスチャへ変換。`player_views`、`enemy_views` は5方向と左右反転から8方向を用意。`icon` は物資等の絵を作る |
| [player_pixels.gd](../scripts/player_pixels.gd) | 現行のプレイヤー画像生成元。`recipe(job)` が服や髪などを選び、`generate` が23×23の絵を組み立て、2倍に拡大 |
| [player_sprites.gd](../scripts/player_sprites.gd) | 生成済みの `SPRITES`。キャラクターの文字列キーごとに色とポーズ別・方向別の文字列を格納 |
| [enemy_designs.gd](../scripts/enemy_designs.gd) | 敵番号別の `DESIGNS`。形状、中心、寸法、材質を指定し、生成時に立体パーツを組み立てるためのデータ |
| [enemy_model.gd](../scripts/enemy_model.gd) | `expand` でパーツを展開し、`render` で立体形状の交差、陰影、輪郭を計算。方向順や画像サイズはプレイヤー生成でも参照 |
| [enemy_sprites.gd](../scripts/enemy_sprites.gd) | 敵番号ごとの生成済み `SPRITES`。色と方向別の文字列を保持し、実行時の立体描画を省く |
| [enemy_art.gd](../scripts/enemy_art.gd) | `spec` で敵の絵と配色を返す。`finished_sprite` で生成絵・手描き絵を選択し、形状から描く場合は `shape_spec` を使用 |
| [enemy_pixels.gd](../scripts/enemy_pixels.gd) | `art` が `pixels` の敵に使う手描き画像の格納先。色と1方向または5方向の絵を保持 |
| [player_designs.gd](../scripts/player_designs.gd) | プレイヤーを立体パーツで定義したデータ。頭・腕・脚等の取り付け先を持つ。現行の `render_players.gd` からは参照されない |
| [player_model.gd](../scripts/player_model.gd) | 立体版の `player_parts` と `render`。体形とポーズを調整しEnemyModelで描画する。現行のプレイヤー画像生成経路には含まれない |

## 画像生成

以下はファイル間のデータの流れ。通常起動では生成済みの2本を読み込む。絵を変更する場合は生成元を編集する。

```text
catalog.CHARACTERS + player_pixels.generate
    → tests/render_players.gd → player_sprites.gd → pixel_art.player_views
enemy_designs.DESIGNS + enemy_model.render
    → tests/render_enemies.gd → enemy_sprites.gd  → pixel_art.enemy_views
```

プロジェクト直下で必要な方だけ実行する。以下は生成済みのGDファイルを上書きし、確認用画像も出力する。プレイヤーを一部だけ試す場合は `--only=名前` を追加すると、一覧画像のみを出力できる。

```sh
godot3 --path . --no-window -s tests/render_players.gd --sheet=/tmp/players.png
godot3 --path . --no-window -s tests/render_enemies.gd --sheet=/tmp/enemies.png
```

## テスト一覧

[run_tests.sh](../run_tests.sh) はプロジェクトを一時領域にコピーし、ユーザーデータの保存先も分けてから全18本を実行する。`shared_ui.gd` はさらに `--touch` 付きで実行する。画像を生成する2本を個別実行した場合とは書き込み先が異なる。

```sh
./run_tests.sh
# 移動の判定だけを確認する場合
godot3 --path . --no-window --audio-driver Dummy -s tests/diagonal.gd
```

| ファイル | 確認する内容・出力 |
|---|---|
| [attributes.gd](../tests/attributes.gd) | 初期ボーナス、実効能力、先制、成長ポイントの配分とターン確定、視界 |
| [cpu.gd](../tests/cpu.gd) | 回復スキルの選択、出口への一歩、罠の発見・所有状況による行動の違い |
| [diagonal.gd](../tests/diagonal.gd) | 斜め移動、壁角の通過制限、経路と射程の整合 |
| [hole.gd](../tests/hole.gd) | 落とし穴の出現階、被害、空きマスへの着地、共通階から個人区画への帰還 |
| [skills.gd](../tests/skills.gd) | 小さな固定マップでスキルごとの対象、効果、SP消費を確認 |
| [enemies.gd](../tests/enemies.gd) | 255階の出現種・門番の配置、255種の戦闘処理、個別能力の確認 |
| [enemy_status.gd](../tests/enemy_status.gd) | 敵の特殊能力による状態異常、効果期限、範囲効果の発生条件 |
| [input_handler.gd](../tests/input_handler.gd) | 入力分類、画面状態ごとの制限、マウスの押下と解放、タップの境界 |
| [loading.gd](../tests/loading.gd) | ロード画面が全画像を小分けに作り、`main.tscn` に渡して切り替えること |
| [enemy_editor.gd](../tests/enemy_editor.gd) | 敵キャラエディタの動作 |
| [held_step.gd](../tests/held_step.gd) | 固定通路で短押しは1歩、押し続けた場合は連続移動になること |
| [shared_ui.gd](../tests/shared_ui.gd) | 画面サイズと余白、ボタンの収まり、装備画面の表示位置とクリック位置。通常とタッチの両方で実行 |
| [profile.gd](../tests/profile.gd) | 名前、キャラ、モノクロ設定の保存・復元、ファイル欠落や不正な型への対応 |
| [animation.gd](../tests/animation.gd) | マス内の描画位置、歩行補間、攻撃・被弾のフレーム、敵の移動表示 |
| [sprite_size.gd](../tests/sprite_size.gd) | 方向別の画像寸法、パレット、輪郭、プレイヤーの拡大単位 |
| [enemy_sheet.gd](../tests/enemy_sheet.gd) | 255種の絵の寸法・色・重複を検査。`--write-sheet` 指定時は `res://enemies.png` を出力 |
| [render_players.gd](../tests/render_players.gd) | プレイヤー画像の生成ツール。職業名を生成関数に渡し、キャラキー別に格納。`--poses` で確認用のポーズを絞る |
| [render_enemies.gd](../tests/render_enemies.gd) | 敵画像の生成ツール。立体定義から方向別の絵を生成し、`--sheet` で一覧を出力 |

**確認範囲**　この一覧に複数の端末を接続する専用の通信テストはない。通信変更時は、ロビー設定の権限、全員準備での開始、同じターンの選び直し、切断と再接続、結果からの復帰を複数クライアントで確認する。
