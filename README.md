# Strand Shape Audits

[日本語](#日本語) · [English](#english)

## 解説図 / Illustrated workflow

Blenderで髪型を再構築・改修し、Leanで測定結果を検査する流れです。
The diagram shows how Blender reconstructs and edits the hair and where Lean checks the resulting measurements. The illustrations are in Japanese; the text guide below is bilingual.

[![髪型改修の全体図 / Hair editing workflow: reconstruction, three editing paths, and validation](docs/images/Hair-Workflow-JA.png)](docs/images/Hair-Workflow-JA.png)

<details>
<summary>ソース対応図を見る / Show the source map</summary>

[![ソース対応図 / Source map: Blender authoring, Lean validators, and editable mesh checks](docs/images/Hair-Source-Map-JA.png)](docs/images/Hair-Source-Map-JA.png)

</details>

## 日本語

髪を短くしたとき、毛先と一緒に根元まで動いていないか。長くしたとき、襟や肩に新しい食い込みができていないか。制作前後に採取した **JSON の測定記録**を Lean 4 で検査します。どちらを使うかは、完成した髪の長さではなく、加えた変更で選んでください。

| 変更 | 検査器と手順 | 必要なファイル | 主な確認点 |
|---|---|---|---|
| 二段階で短くする | [短縮版 `cut/1`](strand-cut-audit/README.md) | 測定記録 1 個 | 根元・断面・対象外の束、16 状態での操作と復帰 |
| 側面と後ろを伸ばす | [伸長版 `extension/1`](strand-extend-audit/README.md) | 事前に固定した計画と測定記録の 2 個 | 束ごとの長さと毛先の高さ、ウェイト、9 姿勢での襟・肩との交差 |

### ノード再構築後のスタイルアンケート

原型を再構築した編集用 .blend と一緒に、この記入内容を作業担当者やエージェントに渡します。[日本語テンプレート](examples/hair-style-questionnaire.ja.txt) · [英語テンプレート](examples/hair-style-questionnaire.en.txt)

```text
再構築済みBlenderファイル：./input/character-reconstructed.blend
ベースの髪型：セミディ
足したい特徴：姫カット、ゆるい束感
分け目：本人の左寄り
つむじ：頭頂中央よりやや後ろ
前髪：眉上まで／分け目から本人の右へ／毛先は内へ
後頭部：襟足まで／つむじから下へ／毛先は内へ
左側：耳の下まで／こめかみから後ろ下へ
右側：あごまで／こめかみから前下へ
ウェーブ：弱め／大きなうねり／毛先寄り
色：根元は藍黒／毛先はすみれ色／グラデ開始は各束の根元から60%
```

左右は本人基準です。部位ごとの指定は髪型名より優先します（例：後頭部は「セミディ」に合わせて伸ばさず、襟足まで）。この TXT は**見た目の希望を伝える指示書**です。造形手順やボーンの設定は別に管理し、Lean の検査には編集前後の測定 JSON を渡します。アンケートを渡すだけで自動生成・検査されるわけではありません。

### 合成例を試す

Lean **4.19.0** の標準配布だけで両方を試せます。`lean` を PATH に通すか、elan で `elan toolchain install leanprover/lean4:v4.19.0` を実行してください。各フォルダの `lean-toolchain` が版を指定します。導入後はオフラインで動作します。以下はこの README のあるフォルダから順に実行します。

```sh
cd strand-cut-audit
lean --version
lean --run Audit.lean check fixtures/good.json
cd ../strand-extend-audit
lean --version
lean --run Extend.lean check-strict fixtures/ribbon-plan.json fixtures/ribbon-evidence.json
```

短縮版は `STRUCTURE_OK`、伸長版は `PASS extension/1` で始まる行を表示し、どちらも終了コード 0 なら成功です。短縮版の `REJECT` と伸長版の `FAIL` は検査不合格です。伸長版の通常モード `check` は、途中値に問題があっても終了コード 0 を返す場合があります。途中値も合否に含める場合は上の `check-strict` を使います。

### 自分のデータで使う

1. 上の表から手順を選び、編集前に座標系・毛束の対応・測定条件を固定します。短縮版の `plan` 出力は作業用の指示書で、伸長版の計画ファイルには使えません。
2. 別途用意した計測ツールで各状態を実測し、UTF-8 の JSON に書き出します。実測の座標、識別子、ハッシュを共有する場合は、事前に共有範囲を確認してください。
3. 検査後は原型と完成形を同じカメラ・照明・姿勢で見比べます。片方の検査に通っても、もう片方の合格を意味しません。

同梱例はすべて架空のデータです。特定モデルの素材・実測値、編集ツール、計測ツールは含みません。Lean は髪型の生成、元ファイルの照合、交差の計算、見た目の判定を行いません。未測定の姿勢や連続動作の安全性、個別モデルへの適合性は別途確認してください。

3 つの README は日英併記です。短縮版の[作業手順](strand-cut-audit/docs/SOP.md)・[測定仕様](strand-cut-audit/docs/Evidence.md)・[リリースノート](strand-cut-audit/RELEASE_NOTES.md)は日本語、伸長版の[測定仕様](strand-extend-audit/Evidence.md)は英語です。

## English

Did shortening the tips move the roots too? Did longer hair introduce new intersections at the collar or shoulder? These Lean 4 tools check **JSON measurements** collected before and after an edit. Choose by the change you made, not the length of the finished hair.

| Edit | Validator and instructions | Files required | Main checks |
|---|---|---|---|
| Shorten in two stages | [Cut `cut/1`](strand-cut-audit/README.md#english) | One evidence file | Roots, cross-sections, out-of-scope strands, controls and restoration across 16 states |
| Lengthen the sides and back | [Extend `extension/1`](strand-extend-audit/README.md#english) | A plan frozen in advance and an evidence file | Length and tip height per strand, skin weights, collar and shoulder intersections in nine poses |

### Hair style questionnaire after node reconstruction

Give the completed questionnaire and the editable reconstructed .blend to the artist or agent carrying out the edit. [English template](examples/hair-style-questionnaire.en.txt) · [Japanese template](examples/hair-style-questionnaire.ja.txt)

```text
Reconstructed Blender file: ./input/character-reconstructed.blend
Base hairstyle: mid-length
Features to add: hime-cut side framing, softly separated locks
Parting: slightly left of center
Crown whorl: slightly behind the center of the crown
Fringe: above the eyebrows / from the part toward the right / tips curl inward
Back: nape length / down from the whorl / tips curl inward
Left side: just below the ear / backward and down from the temple
Right side: chin length / forward and down from the temple
Wave: gentle / broad / concentrated near the tips
Color: blue-black roots / violet tips / gradient starts 60% along each strand
```

Use the character's own left and right. A region-specific instruction overrides the base style name: in this example the back ends at the nape rather than being extended to mid-length. This TXT is a **visual brief**. Keep construction steps and rig settings separate, and run the Lean checks on separate before-and-after evidence in JSON. The questionnaire itself does not generate or validate a hairstyle.

### Try the synthetic examples

Both examples need only the standard **Lean 4.19.0** distribution. Put `lean` on your PATH or, with elan, run `elan toolchain install leanprover/lean4:v4.19.0`. Each subdirectory has a `lean-toolchain` file that selects the version. The checks run offline after installation. Run these commands in order from the folder containing this README.

```sh
cd strand-cut-audit
lean --version
lean --run Audit.lean check fixtures/good.json
cd ../strand-extend-audit
lean --version
lean --run Extend.lean check-strict fixtures/ribbon-plan.json fixtures/ribbon-evidence.json
```

Expect a line starting with `STRUCTURE_OK` for Cut and `PASS extension/1` for Extend, both with exit code 0. Cut reports a failed check as `REJECT`; Extend reports it as `FAIL`. Extend's default `check` mode can return 0 despite an intermediate defect. Use `check-strict` as above to make those defects fail the check.

### Use your own data

1. Choose a workflow from the table. Freeze the coordinate frame, strand mapping and measurement conditions before editing. Cut's `plan` output is a work schedule, not a valid plan file for Extend.
2. Use a separate measurement tool to evaluate each state and export UTF-8 JSON. Before sharing real coordinates, identifiers or hashes, check who is allowed to see them.
3. After the audit, compare the original and final renderings with matching cameras, lighting and poses. Passing one audit does not imply passing the other.

All examples are synthetic. No model assets, real measurements, editor or measurement tool are included. Lean does not generate hair, authenticate source files, compute intersections or judge appearance. Unsampled poses, continuous motion and compatibility with a particular model require separate checks.

All three READMEs are bilingual. Cut's [authoring procedure](strand-cut-audit/docs/SOP.md), [measurement contract](strand-cut-audit/docs/Evidence.md) and [release notes](strand-cut-audit/RELEASE_NOTES.md) are in Japanese. Extend's [measurement contract](strand-extend-audit/Evidence.md) is in English.
