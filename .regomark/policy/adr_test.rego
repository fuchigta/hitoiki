# adr.rego のテスト。opa test .regomark/policy で実行する。
# 肯定ケースは現行の ADR（fixture_test.rego）、否定ケースは合成した入力で確かめる。
package adr_test

import data.adr

# --- 合成入力の部品 -------------------------------------------------------

heading(level, line, text) := {"kind": "heading", "level": level, "line": line, "end_line": line, "text": text, "lang": ""}

para(line, text) := {"kind": "paragraph", "level": 0, "line": line, "end_line": line, "text": text, "lang": ""}

link(line, dest, target, kind) := {"dest": dest, "text": dest, "line": line, "target": target, "kind": kind}

doc(name, blocks, links) := {"path": concat("/", ["docs/adr", name]), "name": name, "meta": {}, "blocks": blocks, "links": links}

input_of(docs) := {"schema_version": 3, "root": ".", "documents": docs, "judgments": []}

# Status の値を差し替えた、4 節が揃った ADR。
adr_with_status(name, status) := doc(
	name, [
		heading(1, 1, "題"),
		heading(2, 3, "Status"),
		para(5, status),
		heading(2, 7, "Context"),
		para(9, "背景"),
		heading(2, 11, "Decision"),
		para(13, "決定"),
		heading(2, 15, "Consequences"),
		para(17, "結果"),
	],
	[],
)

valid_doc := adr_with_status("0001-valid.md", "Accepted")

# 違反のルール ID の集合。
rules(inp) := {d.rule | some d in adr.deny with input as inp}

# --- 肯定ケース -----------------------------------------------------------

test_current_adrs_pass if {
	count(adr.deny) == 0 with input as current_input
}

test_current_adrs_are_three if {
	count(current_input.documents) == 3
}

test_valid_synthetic_passes if {
	count(adr.deny) == 0 with input as input_of([valid_doc])
}

test_status_variants_pass if {
	every s in [
		"Accepted",
		"Accepted（受け入れた決定の内容は「Kani を採用しない」）",
		"Proposed",
		"Deprecated (2026-12-01)",
	] {
		count(adr.deny) == 0 with input as input_of([adr_with_status("0001-a.md", s)])
	}
}

test_rule_ids_cover_all_denies if {
	adr.rule_ids == {"ADR001", "ADR002", "ADR003", "ADR004", "ADR005", "ADR006", "ADR007", "ADR008", "ADR009"}
}

# --- ADR001: ファイル名 ----------------------------------------------------

test_adr001_bad_names if {
	every name in ["001-short.md", "0001_Upper.md", "0001-Upper.md", "adr-0001.md", "0001-.md"] {
		rules(input_of([adr_with_status(name, "Accepted")])) == {"ADR001"}
	}
}

# --- ADR002: 節の欠け ------------------------------------------------------

test_adr002_missing_section if {
	d := doc(
		"0001-a.md", [
			heading(2, 3, "Status"),
			para(5, "Accepted"),
			heading(2, 7, "Context"),
			para(9, "背景"),
			heading(2, 15, "Consequences"),
			para(17, "結果"),
		],
		[],
	)
	denies := adr.deny with input as input_of([d])
	{x.rule | some x in denies} == {"ADR002"}
	some x in denies
	contains(x.message, "Decision")
}

test_adr002_level3_heading_does_not_count if {
	d := doc(
		"0001-a.md", [
			heading(2, 3, "Status"),
			para(5, "Accepted"),
			heading(3, 7, "Context"),
			heading(2, 11, "Decision"),
			heading(2, 15, "Consequences"),
		],
		[],
	)
	rules(input_of([d])) == {"ADR002"}
}

# --- ADR003: 節の重複 ------------------------------------------------------

test_adr003_duplicated_section if {
	d := doc(
		"0001-a.md", [
			heading(2, 3, "Status"),
			para(5, "Accepted"),
			heading(2, 7, "Context"),
			heading(2, 11, "Decision"),
			heading(2, 15, "Consequences"),
			heading(2, 19, "Decision"),
		],
		[],
	)
	denies := adr.deny with input as input_of([d])
	{x.rule | some x in denies} == {"ADR003"}
	some x in denies
	x.line == 19
}

# --- ADR004: 節の順序 ------------------------------------------------------

test_adr004_wrong_order if {
	d := doc(
		"0001-a.md", [
			heading(2, 3, "Status"),
			para(5, "Accepted"),
			heading(2, 7, "Decision"),
			heading(2, 11, "Context"),
			heading(2, 15, "Consequences"),
		],
		[],
	)
	denies := adr.deny with input as input_of([d])
	{x.rule | some x in denies} == {"ADR004"}
	{x.line | some x in denies} == {7}
}

test_adr004_status_last if {
	d := doc(
		"0001-a.md", [
			heading(2, 3, "Context"),
			heading(2, 7, "Decision"),
			heading(2, 11, "Consequences"),
			heading(2, 15, "Status"),
			para(17, "Accepted"),
		],
		[],
	)
	rules(input_of([d])) == {"ADR004"}
}

# --- ADR005: Status が空 ---------------------------------------------------

test_adr005_empty_status if {
	d := doc(
		"0001-a.md", [
			heading(2, 3, "Status"),
			heading(2, 7, "Context"),
			heading(2, 11, "Decision"),
			heading(2, 15, "Consequences"),
		],
		[],
	)
	denies := adr.deny with input as input_of([d])
	{x.rule | some x in denies} == {"ADR005"}
	{x.line | some x in denies} == {3}
}

test_adr005_not_reported_without_status_section if {
	d := doc(
		"0001-a.md", [
			heading(2, 7, "Context"),
			heading(2, 11, "Decision"),
			heading(2, 15, "Consequences"),
		],
		[],
	)
	rules(input_of([d])) == {"ADR002"}
}

# --- ADR006: Status の値 ---------------------------------------------------

test_adr006_bad_status if {
	every s in ["Approved", "accepted", "承認", "Acceptedness", "TBD Accepted"] {
		rules(input_of([adr_with_status("0001-a.md", s)])) == {"ADR006"}
	}
}

# --- ADR007 / ADR008: Superseded -------------------------------------------

superseded(name, dest, target, kind) := doc(
	name, [
		heading(2, 3, "Status"),
		para(5, concat(" ", ["Superseded by", dest])),
		heading(2, 7, "Context"),
		heading(2, 11, "Decision"),
		heading(2, 15, "Consequences"),
	],
	[link(5, dest, target, kind)],
)

test_superseded_with_newer_successor_passes if {
	old := superseded("0001-old.md", "0002-new.md", "docs/adr/0002-new.md", "file")
	new := adr_with_status("0002-new.md", "Accepted")
	count(adr.deny) == 0 with input as input_of([old, new])
}

test_adr007_superseded_without_link if {
	rules(input_of([adr_with_status("0001-a.md", "Superseded")])) == {"ADR007"}
}

test_adr007_successor_link_outside_status_section if {
	d := doc(
		"0001-a.md", [
			heading(2, 3, "Status"),
			para(5, "Superseded"),
			heading(2, 7, "Context"),
			para(9, "0002-new.md を参照"),
			heading(2, 11, "Decision"),
			heading(2, 15, "Consequences"),
		],
		[link(9, "0002-new.md", "docs/adr/0002-new.md", "file")],
	)
	rules(input_of([d, adr_with_status("0002-new.md", "Accepted")])) == {"ADR007"}
}

test_adr007_successor_link_to_non_adr if {
	d := superseded("0001-a.md", "../../GLOSSARY.md", "GLOSSARY.md", "file")
	rules(input_of([d])) == {"ADR007"}
}

test_adr007_successor_missing if {
	# 後継が実在しない: 後継リンクの欠け（ADR007）とリンク切れ（ADR009）の両方
	d := superseded("0001-a.md", "0002-gone.md", "docs/adr/0002-gone.md", "missing")
	rules(input_of([d])) == {"ADR007", "ADR009"}
}

test_adr008_successor_older if {
	old := adr_with_status("0001-old.md", "Accepted")
	new := superseded("0002-new.md", "0001-old.md", "docs/adr/0001-old.md", "file")
	denies := adr.deny with input as input_of([old, new])
	{x.rule | some x in denies} == {"ADR008"}
	some x in denies
	x.path == "docs/adr/0002-new.md"
}

test_adr008_supersedes_itself if {
	d := superseded("0003-a.md", "0003-a.md", "docs/adr/0003-a.md", "file")
	rules(input_of([d])) == {"ADR008"}
}

test_adr008_cycle if {
	# 0001 → 0002 は正しい向きだが、0002 が 0001 を後継として指し返すと循環になる
	a := superseded("0001-a.md", "0002-b.md", "docs/adr/0002-b.md", "file")
	b := superseded("0002-b.md", "0001-a.md", "docs/adr/0001-a.md", "file")
	denies := adr.deny with input as input_of([a, b])
	{x.rule | some x in denies} == {"ADR008"}
	{x.path | some x in denies} == {"docs/adr/0002-b.md"}
}

# --- ADR009: リンク切れ ----------------------------------------------------

test_adr009_missing_link if {
	d := doc("0001-a.md", valid_doc.blocks, [link(9, "../../NOPE.md", "NOPE.md", "missing")])
	denies := adr.deny with input as input_of([d])
	{x.rule | some x in denies} == {"ADR009"}
	{x.line | some x in denies} == {9}
}

test_adr009_ignores_external_and_outside if {
	d := doc("0001-a.md", valid_doc.blocks, [
		link(9, "https://example.com/", "", "external"),
		link(9, "#context", "", "external"),
		link(13, "../../../other/x.md", "../other/x.md", "outside"),
		link(13, "../../crates", "crates", "dir"),
	])
	count(adr.deny) == 0 with input as input_of([d])
}
