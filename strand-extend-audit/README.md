# Strand Extend Audit · `extension/1`

[日本語](#日本語) · [English](#english) · [一覧 / Overview](../README.md)

## 日本語

側面（`side`）と後ろ（`back`）の毛束を伸ばしたときに、長さ、根元、断面、ウェイト、襟や肩との交差が事前の条件に収まったかを検査します。入力は **編集前に固定した計画と、実測記録の JSON 2 個**です。

### 合成例とテスト

Lean **4.19.0** の標準配布を使います。`lean` を PATH に通すか、elan で `elan toolchain install leanprover/lean4:v4.19.0` を実行してください。このフォルダの `lean-toolchain` が版を指定します。以下はすべて `strand-extend-audit` で実行します。最初の 2 例にモデル、Blender、Python は不要です。

```sh
lean --version
lean --run Extend.lean check-strict fixtures/ribbon-plan.json fixtures/ribbon-evidence.json
lean --run Extend.lean check-strict fixtures/tube-plan.json fixtures/tube-evidence.json
```

`ribbon` はウェイトを固定した帯、`tube` は断面の回転と承認済みのウェイト移動を含む、曲がった三角断面の筒です。どちらも架空のデータで、次の行を表示して終了コード 0 になります。

```text
PASS extension/1: endpoint and sampled intermediate checks
```

追加テストには Python 3 の標準ライブラリを使います。最後に `27 extension CLI cases verified` と表示されれば成功です。`python3 synthetic.py` は合成例を再生成し、`fixtures/` 内の 4 ファイルを上書きします。通常の検査やテストには再生成は不要です。

```sh
python3 tests.py
```

### 自分の計画と測定記録を作る

1. **計画を固定する。** [計画例](fixtures/ribbon-plan.json)を参考に、編集前に UTF-8 の `plan.json`（`extension/plan-1`）を作ります。頭部ローカル座標系（右手系・上向きが +Z）を固定し、座標は整数 nm、操作値は 0〜1000 の整数とします。完成値 `releaseDial` は側面・後ろとも正の値です。`sampleDials` には側面のみ、後ろのみ、両方とも 0 と完成値の間にある組を最低 1 組ずつ含めます。校正と完成はここに含めません。
2. **対象と上限を決める。** `strands` に束 ID、領域、根元からの断面列 `stations` を記録し、全頂点を一度ずつ割り当てます。前髪、対象外の束、可動束の根元 2 断面は固定します。各断面の移動上限、断面内の点間距離の許容差、可動束ごとの弧長の最小増分 `minArcGainNm` と毛先の最小下降量 `minTipDropNm` を指定します。必要なら毛先の高さ上限 `maxTipZNm` も加えます。結果に合わせて計画を書き換えないでください。
3. **外部で実測する。** [測定例](fixtures/ribbon-evidence.json)を参考に、UTF-8 の `evidence.json`（`extension/evidence-1`）を作ります。校正 `calibrated`、完成 `release`、指定した全途中値 `intermediate`、完成状態の再読込 `reopen`、両操作値を 0 に戻した `reset` を記録します。各状態で同じ頂点順の全座標と、接続・UV・材質・リグ構成・ウェイトのハッシュなどを採取します。
4. **襟と肩を別々に測る。** `garment` には 9 姿勢 × 2 領域（`collar` と `shoulder`）× 全操作値の組（校正・完成・各途中値）につき 1 行ずつ必要です。姿勢と検査対象を固定し、交差した三角面の組を `hairTri`・`objectKey`・`garmentTri` で記録します。空の配列は「測定して交差なし」を意味し、未測定の代わりには使えません。

姿勢 ID は `neutral`、`headLeft`、`headRight`、`headDown`、`headUp`、`shrug`、`reach`、`armsLevel`、`combined` です。角度や動かす方向は測定前に別途決めて記録します。詳細は[測定仕様（英語）](Evidence.md)と[型定義](Extend.lean)を参照してください。

### ウェイトと交差の扱い

- 既定の `locked` はウェイトのハッシュを固定し、個別のウェイト配列を使いません。`distal-transfer` は、可動束の後半で事前に指定した頂点に限り、元の骨から移動先の骨への移し替えを上限内で認めます。この場合は各状態で全頂点のウェイトを記録し、各頂点の合計を 1,000,000 とします。リグ構成は変えません。
- リセット時の座標は必ず校正時に戻します。`keepTransferOnReset` が `true` なら完成時のウェイトを保持し、既定の `false` なら校正時のウェイトに戻します。
- **交差の件数ではなく、組を比較します。** 同じ姿勢・領域の校正時にあった組は残っても消えても構いません。完成時に別の組が増えれば、総数が同じでも不合格です。合格は「交差ゼロ」を意味しません。

### 検査と結果

計画、実測記録の順に指定します。途中値の問題も不合格にするなら、2 行目の `check-strict` を選びます。

```sh
lean --run Extend.lean check plan.json evidence.json
lean --run Extend.lean check-strict plan.json evidence.json
```

| 出力 | 意味 |
|---|---|
| `PASS extension/1`（終了 0） | 完成値と指定した途中値が規則に適合しました。 |
| `WARN:` と `PASS endpoint only`（終了 0） | 通常の `check` で完成値は合格。途中のメッシュ、ウェイト、交差などに問題があります。 |
| `WARN:` と `FAIL strict:`（終了 1） | 同じ途中値の問題を `check-strict` で不合格にしました。 |
| `FAIL:`（終了 1） | 計画、校正、完成、復帰、必要な測定の欠落などに問題があります。どちらのモードでも不合格です。 |

失敗理由は標準エラー、警告と合格結果は標準出力に出ます。引数やモードの誤りは終了 2 です。

### 適用範囲

モデルや実測データは含みません。Lean は提出された記録同士を照合します。髪の生成、重力や揺れの計算、元ファイルからの抽出、ハッシュや交差の再計算は行いません。食い込みの深さ、対象外の部位、未測定の姿勢や連続動作は別途検証してください。原型と完成形の正面・横・背面を同条件で見比べ、束の重なり、意図しない隙間、毛先のまとまりを確認します。合成例の成功だけでは個別モデルへの適合性は判断できません。

## English

Check whether lengthening the side and back strands met the agreed limits for length, roots, cross-sections, skin weights and collar or shoulder intersections. Supply **two JSON files: a plan frozen before editing and a record of measurements**.

### Synthetic examples and tests

Use the standard **Lean 4.19.0** distribution. Put `lean` on your PATH or, with elan, run `elan toolchain install leanprover/lean4:v4.19.0`. This folder's `lean-toolchain` selects the version. Run all commands from `strand-extend-audit`. The first two examples need no model, Blender or Python.

```sh
lean --version
lean --run Extend.lean check-strict fixtures/ribbon-plan.json fixtures/ribbon-evidence.json
lean --run Extend.lean check-strict fixtures/tube-plan.json fixtures/tube-evidence.json
```

`ribbon` uses strips with locked skin weights. `tube` uses curved triangular tubes with rotating cross-sections and approved weight transfers. Both examples are synthetic. Each prints this line and exits with code 0:

```text
PASS extension/1: endpoint and sampled intermediate checks
```

The optional test suite uses the Python 3 standard library. Expect `27 extension CLI cases verified` at the end. Running `python3 synthetic.py` regenerates and overwrites four files in `fixtures/`. Regeneration is not required for the checks or tests.

```sh
python3 tests.py
```

### Prepare your own plan and evidence

1. **Freeze the plan.** Before editing, use the [example plan](fixtures/ribbon-plan.json) to prepare UTF-8 `plan.json` (`extension/plan-1`). Fix a right-handed, head-local frame with +Z up. Use integer nanometres for positions and integers from 0 to 1000 for controls. Both `side` and `back` in `releaseDial` must be positive. Include a side-only setting, a back-only setting and at least one pair with both controls strictly between zero and their release values in `sampleDials`. Exclude calibration and release from that list.
2. **Define scope and limits.** In `strands`, record each strand's ID, zone and root-to-tip `stations`, assigning every vertex exactly once. Pin the fringe, untouched strands and the first two stations of active strands. Set motion limits per station, the tolerance for within-section distances, and each active strand's minimum arc length gain (`minArcGainNm`) and minimum tip drop (`minTipDropNm`). Optionally add a maximum tip height (`maxTipZNm`). Do not revise the plan to fit the result.
3. **Measure externally.** Use the [example evidence](fixtures/ribbon-evidence.json) to prepare UTF-8 `evidence.json` (`extension/evidence-1`). Record the baseline (`calibrated`), endpoint (`release`), every planned `intermediate` state, the reopened endpoint (`reopen`) and both controls returned to zero (`reset`). For each, collect all positions in stable vertex order and signatures including connectivity, UV, material, rig layout and skin-weight hashes.
4. **Measure collar and shoulder separately.** In `garment`, supply one row for each combination of nine poses, two zones (`collar` and `shoulder`) and all dial pairs (calibration, release and each intermediate). Keep each pose and inspected region consistent. Identify intersecting triangle pairs by `hairTri`, `objectKey` and `garmentTri`. An empty pair list means a measured region had no intersections. Never use one to stand in for a missing measurement.

The required pose IDs are `neutral`, `headLeft`, `headRight`, `headDown`, `headUp`, `shrug`, `reach`, `armsLevel` and `combined`. Define and record angles and directions separately before measurement. See the [measurement contract (English)](Evidence.md) and [type definitions](Extend.lean) for details.

### Weights and intersections

- The default `locked` policy fixes the binding hash and uses no explicit weight arrays. With `distal-transfer`, only preapproved vertices in the movable latter half of a strand can transfer weight from a named donor bone to a named receiver, within the agreed cap. Supply all vertex weights in every state, summing to 1,000,000 per vertex. Keep the rig layout unchanged.
- Reset must always restore the calibrated positions. With `keepTransferOnReset` set to `true`, retain the endpoint weights; with the default `false`, restore the calibrated weights.
- **The checker compares pairs, not counts.** An existing pair in the same pose and zone at calibration can remain or disappear. A new pair at the endpoint fails even if the total is unchanged. A pass does not mean zero intersections.

### Run the check and read the result

Pass the plan first and the evidence second. Choose the second command, `check-strict`, if intermediate defects should fail the check.

```sh
lean --run Extend.lean check plan.json evidence.json
lean --run Extend.lean check-strict plan.json evidence.json
```

| Output | Meaning |
|---|---|
| `PASS extension/1` (exit 0) | The endpoint and specified intermediate samples meet the rules. |
| `WARN:` and `PASS endpoint only` (exit 0) | In normal `check` mode, the endpoint passed but an intermediate mesh, skin-weight or intersection check failed. |
| `WARN:` and `FAIL strict:` (exit 1) | `check-strict` treats the same intermediate defects as a failure. |
| `FAIL:` (exit 1) | A plan, calibration, endpoint or restoration rule failed, or required samples were missing. Both modes reject the result. |

Failure reasons go to standard error; warnings and passes go to standard output. Incorrect arguments or mode return 2.

### Scope

No model or real measurements are included. Lean compares supplied records. It does not generate hair, simulate gravity or sway, extract data from assets, or recompute hashes or intersections. Check penetration depth, other body regions, unsampled poses and continuous motion separately. Compare matching front, side and rear views of the original and final result for overlaps, unwanted gaps and the shape of the tips. Passing the synthetic examples alone does not establish compatibility with a particular model.
