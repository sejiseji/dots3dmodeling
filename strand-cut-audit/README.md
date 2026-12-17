# Strand Cut Audit · `cut/1`

[日本語](#日本語) · [English](#english) · [一覧 / Overview](../README.md)

## 日本語

毛束を二段階で短くしたときに、根元、断面、変更対象外の束が保たれたかを検査します。入力は外部で測定した **JSON 1 個**です。眉や耳の見え方と接触は、構造の合否とは分けて報告します。

### 合成例と自己テスト

Lean **4.19.0** の標準配布を使います。`lean` を PATH に通すか、elan で `elan toolchain install leanprover/lean4:v4.19.0` を実行してください。このフォルダの `lean-toolchain` が版を指定します。モデル、Blender、Python は不要です。以下はすべて `strand-cut-audit` で実行します。

```sh
lean --version
lean --run Audit.lean test
lean --run Audit.lean check fixtures/good.json
```

`test` の途中の `rejected:` は、異常例を意図どおり検出した記録です。最後の行が次の 1 行目なら自己テスト成功です。続く `good.json` は架空の帯 5 本・40 頂点で、2 行目を表示します。どちらも終了コード 0 です。

```text
TEST_OK 19 expected rejections, 1 accepted, 1 warned
STRUCTURE_OK strands=5 vertices=40 brow=target ear=target finalEarHits=0 sampledMiddleContact=false visual=REVIEW continuous=UNPROVEN
```

次は意図的な不合格例です。`REJECT sigs or count at 4` と表示して終了コード **1** になるのが正常です。

```sh
lean --run Audit.lean check fixtures/bad_topology.json
```

### 自分の測定記録を作る

```sh
lean --run Audit.lean plan > plan.json
lean --run Audit.lean toy > toy.json
lean --run Audit.lean check toy.json
```

`plan` は作業順 `order` と測定する 16 状態 `probes` を出力します。`toy` は `good.json` と同じ合成例を出力します。繰り返し文字のハッシュは例示用です。`>` は同名ファイルを上書きするため、出力先を先に確認してください。検査に渡すのは計画ではなく **実測記録だけ**です。

1. **校正する。** 原型のコピーで、可動髪を固定の生え際や装飾と区別します。原型と校正版を同じ条件で見比べてから、頭部座標系（本人の左・後ろ・上）、頭高、毛束の所属、頂点番号を固定します。まず一束だけで試し、元に戻します。
2. **二段階で短くする。** `cal` → `short` では `base` で後ろと左右を短くします。`short` → `bold` では `fringe` で前髪、`side` で左右を短くします。`hold` と各束の根元 2 断面は固定です。区間の向きを保ち、断面を回転・縮小せずに平行移動します。
3. **外部で実測する。** `probes` の順に実際の操作値を読み戻し、再評価後の全頂点を測ります。操作値は 0〜1000 の整数、座標は整数 nm です。途中値、解除、保存・再読込、復帰を省略しないでください。`reopenBold` は再読込後に値を入れ直す前に測ります。
4. **UTF-8 の `evidence.json` を作る。** [記入例](fixtures/good.json)と [型定義](Audit.lean)を参照し、次の項目を実測値に置き換えます。

| 項目 | 内容 |
|---|---|
| `protocol`, `source`, `basis` | `cut/1`、原型の SHA-256、原点・各軸・頭高。各単位軸は 1,000,000 倍して整数化します。 |
| `locks` | 一意な束 ID と領域、根元から並べた 3 断面以上の `rings`。各断面の中心と 2 点以上の頂点番号を記録し、全頂点を重複なく割り当てます。 |
| `runs` | 16 状態ごとの `probe`、頂点数などと 5 種のハッシュを含む `sigs`、元の番号順の `xyz`、耳と交差する髪側の三角面数 `earHits`。未計測の交差数を 0 で代用しません。 |
| `brows`, `ears` | 完成時の本人左・右の順に、髪を隠した場合の画素数 `total` とそのうち見える画素数 `visible`。眉は正面、耳は各真横で測定し、未計測なら両方 0 とします。 |

```sh
lean --run Audit.lean check evidence.json
```

### 結果の読み方

| 出力 | 意味 |
|---|---|
| `STRUCTURE_OK`（終了 0） | 申告された座標とハッシュが構造規則に適合。根元、断面内の相対位置、変更範囲、毛先の上昇、指定点の補間と復帰を含みます。 |
| `REJECT`（終了 1） | JSON の形式または検査規則が不一致。最初の理由を標準エラーに出します。 |
| `brow`, `ear` | 両側とも眉 80% 以上、耳 70% 以上なら各項目が `target`。未達の `below` や未計測の `unmeasured` でも構造検査は通り得ます。 |
| `finalEarHits`, `sampledMiddleContact` | 完成時の交差数と、途中 4 点のいずれかで接触があったか。完成時と再読込時の件数一致は必須ですが、0 件である必要はありません。 |

引数の誤りは終了 2、検査器が実行時に Lean の版違いを検出すると終了 3 です。

### 適用範囲

モデルや実測データは含みません。検査器は髪を生成せず、元ファイルを開いたり、座標を抽出したり、ハッシュや交差を再計算したりしません。`visual=REVIEW` は目視確認が必要、`continuous=UNPROVEN` は測定点の間の動きが未検証という意味です。原型と完成形を同じ画角で見比べ、分け目、重なり、毛先、意図しない隙間を確認してください。メッシュごとの適合性も別途確認が必要です。

補足資料（日本語）：[制作と採取の手順](docs/SOP.md) · [JSON の項目と許容差](docs/Evidence.md) · [リリースノート](RELEASE_NOTES.md)

## English

Check whether a two-stage haircut preserved the roots, cross-sections and untouched strands. The input is **one JSON file** of externally collected measurements. Brow and ear visibility and ear contact are reported separately from the structural verdict.

### Synthetic example and self-test

Use the standard **Lean 4.19.0** distribution. Put `lean` on your PATH or, with elan, run `elan toolchain install leanprover/lean4:v4.19.0`. This folder's `lean-toolchain` selects the version. No model, Blender or Python is needed. Run all commands from `strand-cut-audit`.

```sh
lean --version
lean --run Audit.lean test
lean --run Audit.lean check fixtures/good.json
```

The `rejected:` lines during `test` confirm that invalid examples were caught as intended. The first line below is the last line of a successful self-test. The second is the result for `good.json`, five synthetic strips with 40 vertices. Both commands exit with code 0.

```text
TEST_OK 19 expected rejections, 1 accepted, 1 warned
STRUCTURE_OK strands=5 vertices=40 brow=target ear=target finalEarHits=0 sampledMiddleContact=false visual=REVIEW continuous=UNPROVEN
```

The next example is deliberately invalid. Expect `REJECT sigs or count at 4` and exit code **1**.

```sh
lean --run Audit.lean check fixtures/bad_topology.json
```

### Prepare your own evidence

```sh
lean --run Audit.lean plan > plan.json
lean --run Audit.lean toy > toy.json
lean --run Audit.lean check toy.json
```

`plan` prints the work sequence (`order`) and 16 required states (`probes`). `toy` prints the same synthetic example as `good.json`. Its repeated-character hashes are placeholders. Check the destination first: `>` overwrites a file of the same name. Pass **only the measured evidence** to the checker, not the plan.

1. **Calibrate.** Work on a copy. Distinguish movable hair from the fixed hairline and accessories. Compare the original and calibrated versions under matching conditions, then freeze the head frame (wearer's left, back, up), head height, strand assignments and vertex indices. Test a single strand first and undo the change.
2. **Shorten in two stages.** From `cal` to `short`, use `base` for the back and both sides. From `short` to `bold`, use `fringe` for the front and `side` for both sides. Pin `hold` and the first two cross-sections of every strand. Keep segment directions and translate sections without rotating or scaling them.
3. **Measure externally.** Follow `probes` in order. Read back the actual controls and measure all vertices after each evaluation. Record controls as integers from 0 to 1000 and positions as integer nanometres. Include intermediate settings, undo, save, reopen and restoration. Measure `reopenBold` before reapplying any values after reopening.
4. **Write UTF-8 `evidence.json`.** Follow the [example](fixtures/good.json) and [type definitions](Audit.lean), replacing the following fields with your measurements.

| Fields | Contents |
|---|---|
| `protocol`, `source`, `basis` | `cut/1`, SHA-256 of the original file, origin, axes and head height. Multiply each unit axis by 1,000,000 and round to integers. |
| `locks` | Unique strand ID, region and at least three root-to-tip `rings`. Each ring has a center and at least two vertex indices. Assign every vertex exactly once. |
| `runs` | For each of 16 states: `probe`, `sigs` with mesh counts and five hashes, `xyz` in stable index order, and `earHits`, the number of hair triangles intersecting the ears. Never substitute zero for an unmeasured intersection count. |
| `brows`, `ears` | For each side, wearer's left then right, record pixels with hair hidden (`total`) and how many remain visible (`visible`) in the final state. Use a frontal view for brows and the respective profile for each ear. Set both counts to 0 if unmeasured. |

```sh
lean --run Audit.lean check evidence.json
```

### Read the results

| Output | Meaning |
|---|---|
| `STRUCTURE_OK` (exit 0) | Supplied coordinates and hashes satisfy the structural rules. Checks cover roots, signed section offsets, scope, tip rise, interpolation at the specified points and restoration. |
| `REJECT` (exit 1) | The JSON format or a rule failed. The first reason is written to standard error. |
| `brow`, `ear` | Each reports `target` if both sides reach its threshold: 80% for brows, 70% for ears. A structural pass can still report `below` or `unmeasured`. |
| `finalEarHits`, `sampledMiddleContact` | Final intersection count and whether any of four intermediate samples had contact. The final and reopened counts must agree, but need not be zero. |

Invalid arguments return 2. A Lean version mismatch detected at runtime by the checker returns 3.

### Scope

No model or real measurements are included. The checker does not generate hair, open source assets, extract coordinates or recompute hashes or intersections. `visual=REVIEW` requires a visual check; `continuous=UNPROVEN` leaves motion between samples unverified. Compare matching views of the original and final result for parting, overlaps, tips and unwanted gaps. Confirm suitability for each mesh separately.

Further reading (Japanese): [authoring and measurement procedure](docs/SOP.md) · [JSON fields and tolerances](docs/Evidence.md) · [release notes](RELEASE_NOTES.md)
