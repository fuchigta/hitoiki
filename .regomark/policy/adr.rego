# ADR（docs/adr/*.md）の構造ルール。regomark check で評価する（設定は .regomark.yaml）。
# 構造だけを見る。意味の判定（judge）や warn は持たない。
# 入力の形は `regomark dump` で確かめられる。テストは adr_test.rego。
package adr

schema_version := 3

rule_ids := {
	"ADR001", # ファイル名が NNNN-title.md
	"ADR002", # 必須の節（Status / Context / Decision / Consequences）がある
	"ADR003", # 必須の節が 1 回だけ現れる
	"ADR004", # 必須の節が決まった順序で並ぶ
	"ADR005", # Status 節が空でない
	"ADR006", # Status の値が許容する語で始まる
	"ADR007", # Superseded の ADR は Status 節に実在する後継 ADR へのリンクを持つ
	"ADR008", # 後継 ADR は自身より新しい（番号が大きい）
	"ADR009", # 文書内のリンク先（リポジトリ内のファイル・ディレクトリ）が実在する
}

# 必須の節（レベル 2 の見出し）と、その順序。
sections := ["Status", "Context", "Decision", "Consequences"]

# Status の値はこれらの語で始まる。後ろに注記（例: 「Accepted（…）」）が続いてもよい。
status_pattern := `^(Accepted|Proposed|Deprecated|Superseded)\b`

name_pattern := `^\d{4}-[a-z0-9-]+\.md$`

# 文書内の、名前が name のレベル 2 見出しの行番号（出現順）。
section_lines(doc, name) := [b.line |
	some b in doc.blocks
	b.kind == "heading"
	b.level == 2
	b.text == name
]

# 文書内の最初の name 節の見出しの添字。
section_index(doc, name) := min({i |
	some i, b in doc.blocks
	b.kind == "heading"
	b.level == 2
	b.text == name
})

# 添字 i の見出しから始まる節の終わり（次のレベル 2 以上の見出しの行。無ければ文書の最後の次の行）。
section_end(doc, i) := min({b.line |
	some j, b in doc.blocks
	j > i
	b.kind == "heading"
	b.level <= 2
} | {max({b.end_line | some b in doc.blocks}) + 1})

# Status 節の本文（見出しを除くブロック）。
status_body(doc) := [b |
	i := section_index(doc, "Status")
	end := section_end(doc, i)
	some j, b in doc.blocks
	j > i
	b.line < end
	b.kind != "heading"
	trim_space(b.text) != ""
]

status_value(doc) := trim_space(status_body(doc)[0].text)

status_line(doc) := doc.blocks[section_index(doc, "Status")].line

# 文書のディレクトリ（docs/adr/0001-x.md -> docs/adr）。
dir_of(path) := regex.replace(path, `/[^/]*$`, "")

base_of(path) := regex.replace(path, `^.*/`, "")

number_of(name) := to_number(substring(name, 0, 4))

# Superseded の ADR の Status 節にある、同じディレクトリの ADR へのリンク。
successor_links(doc) := [l |
	i := section_index(doc, "Status")
	start := doc.blocks[i].line
	end := section_end(doc, i)
	some l in doc.links
	l.line > start
	l.line < end
	dir_of(l.target) == dir_of(doc.path)
	regex.match(name_pattern, base_of(l.target))
]

is_superseded(doc) if startswith(status_value(doc), "Superseded")

# ADR001: ファイル名。
deny contains {
	"rule": "ADR001",
	"path": doc.path,
	"line": 1,
	"message": sprintf("ファイル名は NNNN-title.md（4 桁の番号と英小文字・数字・ハイフン）にすること: %s", [doc.name]),
} if {
	some doc in input.documents
	not regex.match(name_pattern, doc.name)
}

# ADR002: 必須の節が無い。
deny contains {
	"rule": "ADR002",
	"path": doc.path,
	"line": 1,
	"message": sprintf("「## %s」節が無い（必須の節: Status / Context / Decision / Consequences）", [name]),
} if {
	some doc in input.documents
	some name in sections
	count(section_lines(doc, name)) == 0
}

# ADR003: 必須の節が 2 回以上ある。2 回目以降の見出しを指摘する。
deny contains {
	"rule": "ADR003",
	"path": doc.path,
	"line": line,
	"message": sprintf("「## %s」節が複数ある（各節は 1 回だけ置く）", [name]),
} if {
	some doc in input.documents
	some name in sections
	lines := section_lines(doc, name)
	some k, line in lines
	k > 0
}

# ADR004: 必須の節の順序。自分より前に来るべき節が自分より後にあれば指摘する。
deny contains {
	"rule": "ADR004",
	"path": doc.path,
	"line": section_lines(doc, name)[0],
	"message": sprintf("「## %s」節が「## %s」節より前にある（順序は Status → Context → Decision → Consequences）", [name, earlier]),
} if {
	some doc in input.documents
	some k, name in sections
	some e, earlier in sections
	e < k
	section_lines(doc, earlier)[0] > section_lines(doc, name)[0]
}

# ADR005: Status 節が空。
deny contains {
	"rule": "ADR005",
	"path": doc.path,
	"line": status_line(doc),
	"message": "「## Status」節が空（Accepted / Proposed / Deprecated / Superseded のいずれかを書く）",
} if {
	some doc in input.documents
	count(section_lines(doc, "Status")) > 0
	count(status_body(doc)) == 0
}

# ADR006: Status の値が許容する語で始まらない。
deny contains {
	"rule": "ADR006",
	"path": doc.path,
	"line": status_body(doc)[0].line,
	"message": sprintf("Status は Accepted / Proposed / Deprecated / Superseded のいずれかで始めること: %s", [status_value(doc)]),
} if {
	some doc in input.documents
	count(status_body(doc)) > 0
	not regex.match(status_pattern, status_value(doc))
}

# ADR007: Superseded なのに、実在する後継 ADR へのリンクが Status 節に無い。
deny contains {
	"rule": "ADR007",
	"path": doc.path,
	"line": status_line(doc),
	"message": "Superseded の ADR は、Status 節に実在する後継 ADR（同じディレクトリの NNNN-title.md）へのリンクを置くこと",
} if {
	some doc in input.documents
	is_superseded(doc)
	count([l | some l in successor_links(doc); l.kind == "file"]) == 0
}

# ADR008: 後継 ADR が自身より古い（または自身）。古い方を後継として指すと置き換えの向きが逆になり、
# 置き換えの連鎖が循環しうる。後継は常に番号の大きい ADR にする。
deny contains {
	"rule": "ADR008",
	"path": doc.path,
	"line": l.line,
	"message": sprintf("後継 ADR は自身より新しい（番号が大きい）ものにすること: %s", [l.dest]),
} if {
	some doc in input.documents
	is_superseded(doc)
	regex.match(name_pattern, doc.name)
	some l in successor_links(doc)
	number_of(base_of(l.target)) <= number_of(doc.name)
}

# ADR009: リポジトリ内へのリンクの先が無い（または git が無視している）。外部リンクは対象外。
deny contains {
	"rule": "ADR009",
	"path": doc.path,
	"line": l.line,
	"message": sprintf("リンク先が存在しない: %s", [l.dest]),
} if {
	some doc in input.documents
	some l in doc.links
	l.kind == "missing"
}
