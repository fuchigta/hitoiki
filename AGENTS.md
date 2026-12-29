# Hitoiki 開発メモ

用語: `GLOSSARY.md`（ユビキタス言語。画面・CLI・文書・コードの名前はここに揃える。用語を変えるときは先にここを直す）。決定の記録: `docs/adr/`（Nygard 形式の Status / Context / Decision / Consequences、日本語。構造は regomark で検査）。設計: `docs/dev/architecture.md`（コードと食い違う場合はコードが正）。

## 守るべき制約（変更しない）

以下はコードからは見えない。ほとんどはレビューで守る。機械的に止めているのは、`.spotter.yml` の `diff-content`（低レベルフックやキー状態の読み取り、DLL インジェクション・他プロセスのメモリ操作、ポートの待ち受け、HTTP サーバやテレメトリの依存、管理者権限の要求を新しく足すこと）と `publish-false` だけ。ログに出す値、同期・クラウド保存、実績入力フィールド、判断の委ね方、CLI からの網羅には検査がない。

- ローカル完結。データの同期・クラウド保存・テレメトリは持たない。ネットワークに出てよいのは、設定で明示した ICS 取得と OpenAI 互換の自動判定、`hitoiki version --check` の実行時、`general.update_check = true` のときの 1 日 1 回の最新版確認だけ。
- ネットワークポートを開かない。UI は Tauri の WebView 内でのみ表示し、ブラウザ向け配信やローカル HTTP サーバは持たない。プロセス間通信は名前付きパイプ（作成者ユーザーのみアクセス可）。
- キー入力（内容も回数も）を記録しない。低レベルフック（`WH_KEYBOARD_LL` 等）、DLL インジェクション、他プロセスのメモリ読み取りは使わない（`RegisterHotKey` による、設定で指定したショートカットの登録は可。登録した組み合わせの押下通知だけを受け取るもので、キー入力の記録ではない）。管理者権限を要求しない。
- ウインドウタイトル、プロンプト内容、カレンダー ICS URL をログ・診断メッセージに出さない。
- 実績入力フィールドは作らない。実績は常に `activity_segment` から算出し、見積もりは `task.estimate_min`（任意）のみ、計画は `plan_block` で表す。
- 判断はユーザーに委ねる。確信が持てない自動判定は捨てずに `needs_review` にし、ユーザーが確定したものは `segment_confirmation` として最優先で適用する。時間の使い方に良し悪しの評価をつけない（通知・AI 振り返りの文言も同様）。
- すべての機能は CLI から使えるようにする。GUI は CLI と同じ core のロジックの上に載せる。
- ライセンスは MIT OR Apache-2.0 のデュアル（各クレートは `license.workspace = true` で `Cargo.toml` の `[workspace.package]` を継承。依存の permissive 限定は `deny.toml` で検査）。新規クレートには `publish = false` を付ける（spotter の `publish-false` で検査）。

## 構成と横断規約

- Cargo ワークスペース（構成と依存の置き方は `Cargo.toml` が正）。ドメインモデル・スキーマ・設定・時刻は `hitoiki-core` にあり、CLI と Tauri は必ず core の関数を呼ぶ（ロジックの重複禁止）。
- スキーマ変更は既存のマイグレーションを書き換えず、`crates/hitoiki-core/migrations/` に追加して `db.rs` の `MIGRATIONS` に登録する（初回リリース前は 0001 の修正も可）。
- 時刻は UTC の Unix ミリ秒（`Millis = i64`）。現在時刻は `Clock` トレイト経由で取得し、`Utc::now()` などを直接呼ばない（テストのため。`clippy.toml` の `disallowed-methods` で検査し、正当な例外は `#[expect(clippy::disallowed_methods, reason = ...)]` で受ける）。ID は `id::new_id()`（ULID）。
- エラーは `hitoiki_core::Error`。CLI の終了コードは `Error::exit_code()`（0 成功、1 一般、2 引数、3 対象なし、4 曖昧）。
- `HITOIKI_HOME` 環境変数で設定・DB の置き場所を一括で差し替えられる（テスト用）。コメント・ドキュメント・ユーザー向けメッセージは日本語。

## コマンド

- テスト: `cargo test --workspace` / Lint: `cargo clippy --workspace --all-targets -- -D warnings` / フォーマット: `cargo fmt --all`
- 依存の検査: `cargo deny check`（CI も advisories / bans / licenses / sources の全部を見る。advisories は RustSec の DB 次第で変更なしでも落ちうる。直せない指摘は `deny.toml` の `ignore` に理由付きで受け入れる）
- コミット前・CI の検査: `spotter check`（v0.13.0 以上。設置と使い方は `docs/dev/development.md`）。`.githooks/` の commit-msg / pre-push で動くが、spotter が無い環境ではスキップされる（CI の spotter ジョブが必ず検査する）。
- UI を変更したら `ui/` で `pnpm exec vitest run --since-last-run` を実行し、変更の影響範囲だけをテストする（vitest 5.1 の実験的機能。`vitest run --changed <ref>` は Git ref に対して同じことをする）。
- 終える前に `ui/` で `pnpm test` を実行し、全件を通す。

## CI の品質ゲート（値と根拠は各設定・ワークフローのコメントが正）

- 複雑度（cccc、`cccc.toml`、`.github/workflows/check.yml`）と重複（jscpd、`.jscpd.json`、`.github/workflows/jscpd.yml`）はラチェット。改善して実測の最大値・重複率が下がったら閾値も引き下げる。テスト・開発用コードは対象外。jscpd の threshold は行の重複率と比べられる。手元で測るときは CLI の `--ignore` を渡さず `.jscpd.json` を使う（`--ignore` は設定の ignore を置き換える）。
- ミューテーション（`.github/workflows/mutation.yml`、cargo-mutants 27.1.0 + cargo-nextest）: `hitoiki-core` の差分に掛かるミュータントだけを試し、生き残りの上限でゲート。生き残りはテストを足して殺すのが基本。等価ミュータントは `#[mutants::skip]` を使わず上限で受け、超えたら PR に理由を書いて上限を見直す。回し方は `docs/dev/development.md`。
- ADR の構造（`.github/workflows/regomark.yml`、regomark と OPA の版は `mise.toml` / `mise.lock` で固定）。
- GitHub Actions の lint（arbitre、`.github/workflows/arbitre.yml`、版は `mise.toml` / `mise.lock` で固定）: default プロファイルで error が 1 件でもあれば落ちる。baseline は使わず、受け入れる指摘は理由を付けて `.github/arbitre.yaml` の `ignores` に書く（不要になった `ignores` も落ちる）。プロファイル・規則の調整・受け入れた指摘は `.github/arbitre.yaml` が正。
- `pnpm audit engines`（`.github/workflows/audit.yml`）: `ui/` の依存の engines 互換を lockfile で検査。pnpm 12.24.0 以降が要る（`ui/package.json` の `packageManager` と各ワークフローの `version` を揃える）。
- 操作シナリオ（flows、`.github/workflows/ci.yml` の Windows ジョブ）: `ui/scripts/flows/` を全部実行する。再試行なし。利用者の主要な操作の流れの契約なので、通すために期待値を緩めたりシナリオを消したりしない。必要なら理由を PR に書いて確認を待つ。画面構成の変更に合わせた追随修正は可。`.claude/settings.json` の ask は、`ui/scripts/flows/`・実行役の `ui/scripts/flows.mjs`・共通部品（`ui/scripts/lib/harness.mjs`・`ui/scripts/lib/flow.mjs`）の編集前に確認を挟む。`ui/package.json` の `flows` と `ci.yml` は対象外なので、緩める変更はレビューで見る。ask は編集ツール向けで、シェル経由の書き換えは防ぎきれない。守りの本体は CI と、flows を変えた PR のレビュー。
- 性質テスト（proptest、版は `Cargo.toml` で固定）は今は `crates/hitoiki-core/src/timefmt.rs` にあり、ケース数は `with_cases` で明示する。

## ドキュメント

- 利用者向けは `docs/user/`、開発者向けは `docs/dev/`。README.md は概要とリンクだけにして薄く保つ。
- 挙動を変えたら、対応する文書も同じコミットで更新する（対応は `.spotter.yml` の `doc-sync` で検査される）。
- 利用者向けの変更は `CHANGELOG.md` の `[Unreleased]` に反映する（リリース時にまとめて整える。手順は `docs/dev/release.md`）。
- この文書のバッククォート内のパスと Markdown リンクも spotter（doc-paths / doc-links）が実在を検査する。spotter のスキル（spotter-docs / spotter-refactor / spotter-setup / spotter-triage）は `.agents/skills/` と `.claude/skills/` に同梱。

## コミット規約

Conventional Commits 形式 `<type>(<scope>): <日本語の要約>`（type の一覧は `.spotter.yml` の `commit-subject` が正で、`cliff.toml` との一致も検査される）。本文も日本語。マージコミットは検査の対象外。

- scope は任意。crate 名から `hitoiki-` を除いたもの（`core`, `cli`, `daemon`, `app` など）、または `ui`, `docs`, `release`, `adr`, `deps`, `deps-dev` に限る（spotter の `commit-scope` で検査。名前を足すときは `.spotter.yml` の `scopes` を直す）。
- 破壊的変更は `!` を付ける（例: `feat(cli)!: ...`）。

## リリース

バージョンの上げ方、CHANGELOG の作り方、タグの push、インストーラー（NSIS）のローカルビルドと注意点（`externalBin`・`productName`・自動起動エントリ名）は `docs/dev/release.md` を参照。
