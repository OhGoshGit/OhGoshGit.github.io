set shell := ["bash", "-euo", "pipefail", "-c"]

today := `date +%F`

[doc("レシピのヘルプを表示")]
help recipe="":
    #!/usr/bin/env bash
    # Usage: just help [recipe]
    #
    # recipe の docstring を表示します。省略時はレシピ一覧を表示します。
    set -euo pipefail
    if [[ -z "{{recipe}}" ]]; then
      # レシピ名・引数・説明の3列に揃えて表示する
      "{{just_executable()}}" --justfile "{{justfile()}}" --list --unsorted |
        awk '
          NR == 1 { print; next }
          {
            line = $0; sub(/^[ \t]+/, "", line)
            doc = ""
            if ((i = index(line, " # ")) > 0) { doc = substr(line, i + 3); line = substr(line, 1, i - 1) }
            sub(/[ \t]+$/, "", line)
            name = line; args = ""
            if ((j = index(line, " ")) > 0) { name = substr(line, 1, j - 1); args = substr(line, j + 1) }
            n++; names[n] = name; argss[n] = args; docs[n] = doc
            if (length(name) > wn) wn = length(name)
            if (length(args) > wa) wa = length(args)
          }
          END {
            for (k = 1; k <= n; k++)
              printf "    %-*s  %-*s  # %s\n", wn, names[k], wa, argss[k], docs[k]
          }
        '
      exit 0
    fi
    awk -v r="{{recipe}}" '
      !in_r && $0 ~ ("^@?" r "([ \t][^:]*)?:([^=]|$)") { in_r = 1; found = 1; next }
      in_r && /^[ \t]+#!/ { next }
      in_r && /^[ \t]+#/  { line = $0; sub(/^[ \t]+# ?/, "", line); print line; next }
      in_r { exit }
      END { exit !found }
    ' "{{justfile()}}" || { echo "error: unknown recipe: {{recipe}}" >&2; exit 1; }

[doc("新しい記事を作る（--jp で日本語版）")]
[positional-arguments]
new *args:
    #!/usr/bin/env bash
    # Usage: just new <slug> [YYYY-MM-DD] [--jp]
    #
    # 新しいブログ記事のディレクトリを作成します。
    #
    # Arguments:
    #   slug        記事のスラッグ（例: git-clone-specific-branch）
    #   YYYY-MM-DD  記事の日付。省略時は今日
    #
    # Options:
    #   --jp        日本語版として language/jp/posts-jp/ に作成する
    #
    # Creates:
    #   posts/<date>-<slug>/                  （--jp 指定時は language/jp/posts-jp/<date>-<slug>/）
    #   ├── figures/
    #   └── index.qmd   (title: "OGG... ", date: <date>, date-modified: 実行日)
    #
    # Examples:
    #   just new git-clone-specific-branch 2026-11-05
    #   just new git-branch-naming --jp
    #   cd "$(just new git-clone-specific-branch)"
    set -euo pipefail
    slug=""
    date="{{today}}"
    date_set=0
    jp=0
    for a in "$@"; do
      case "$a" in
        --jp) jp=1 ;;
        -h|--help|help)
          exec "{{just_executable()}}" --justfile "{{justfile()}}" help new ;;
        -*)
          echo "error: unknown option: $a" >&2; exit 1 ;;
        *)
          if [[ -z "$slug" ]]; then
            slug="$a"
          elif (( ! date_set )); then
            date="$a"; date_set=1
          else
            echo "error: 引数が多すぎます: $a" >&2; exit 1
          fi ;;
      esac
    done
    if [[ -z "$slug" ]]; then
      exec "{{just_executable()}}" --justfile "{{justfile()}}" help new
    fi
    if [[ ! "$slug" =~ ^[a-z0-9]+(-[a-z0-9]+)*$ ]]; then
      echo "error: slug は小文字英数字とハイフンで指定してください: $slug" >&2
      exit 1
    fi
    if [[ ! "$date" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] || ! date -d "$date" +%F >/dev/null 2>&1; then
      echo "error: date は YYYY-MM-DD 形式で指定してください: $date" >&2
      exit 1
    fi
    base="posts"; (( jp )) && base="language/jp/posts-jp"
    cd "{{justfile_directory()}}"
    dir="$base/$date-$slug"
    if [[ -e "$dir" ]]; then
      echo "error: $dir は既に存在します" >&2
      exit 1
    fi
    mkdir -p "$dir/figures"
    cat > "$dir/index.qmd" <<EOF
    ---
    title: "OGG... "
    author:
       - name: "Ryo Nakagami"
         url: https://github.com/RyoNakagami
    date: "$date"
    date-modified: "{{today}}"
    categories: []
    ---
    EOF
    echo "$dir"

[doc("categories を正規表現で検索して該当記事を一覧表示（--all で全記事）")]
[positional-arguments]
tag-search *args:
    #!/usr/bin/env bash
    # Usage: just tag-search <pattern> [--asc|--desc] [-a]
    #        just tag-search --all [--asc|--desc] [-a]
    #
    # posts/*/index.qmd の frontmatter の categories を正規表現（ERE）で検索し，
    # いずれかの category がマッチした記事ディレクトリを一覧表示します。
    # マッチは category 単位・部分一致・大文字小文字を区別しません（ASCII のみ）。
    # 完全一致させたい場合は ^...$ で囲んでください。
    #
    # Arguments:
    #   pattern  category にマッチさせる正規表現（例: 'git branch', '^git (add|reset)$'）
    #
    # Options:
    #   --all    pattern を指定せず posts/*/index.qmd の全記事を表示する
    #   --asc    date の古い順に表示
    #   --desc   date の新しい順に表示（デフォルト）
    #   -a       ディレクトリではなく index.qmd のパスまで表示
    #
    # Output:
    #   <date>  posts/<dir>  [<categories>]          （-a 指定時は posts/<dir>/index.qmd）
    #
    # Examples:
    #   just tag-search 'git branch'
    #   just tag-search '^git (add|reset)$' --asc
    #   just tag-search 'git clone' -a
    #   just tag-search --all
    set -euo pipefail
    pattern=""
    order="desc"
    show_file=0
    all=0
    for a in "$@"; do
      case "$a" in
        --asc)  order="asc" ;;
        --desc) order="desc" ;;
        -a)     show_file=1 ;;
        --all)  all=1 ;;
        -h|--help|help)
          exec "{{just_executable()}}" --justfile "{{justfile()}}" help tag-search ;;
        -*)
          echo "error: unknown option: $a" >&2; exit 1 ;;
        *)
          if [[ -n "$pattern" ]]; then
            echo "error: pattern は1つだけ指定してください" >&2; exit 1
          fi
          pattern="$a" ;;
      esac
    done
    if (( all )) && [[ -n "$pattern" ]]; then
      echo "error: --all と pattern は同時に指定できません" >&2; exit 1
    fi
    if (( ! all )) && [[ -z "$pattern" ]]; then
      exec "{{just_executable()}}" --justfile "{{justfile()}}" help tag-search
    fi
    # 不正な正規表現を事前に検出する（検索と同じ awk で評価）
    if ! awk -v pat="$pattern" 'BEGIN { if ("" ~ pat) {} }' 2>/dev/null; then
      echo "error: 不正な正規表現です: $pattern" >&2; exit 1
    fi
    sort_opt=(-k1,1); [[ "$order" == "desc" ]] && sort_opt=(-k1,1r)
    cd "{{justfile_directory()}}"
    shopt -s nullglob
    files=(posts/*/index.qmd)
    if (( ${#files[@]} == 0 )); then
      echo "error: posts/*/index.qmd が見つかりません" >&2; exit 1
    fi
    # 全ファイルを1回の awk で処理する．frontmatter（先頭の --- から次の --- まで）だけを読む
    result=$(
      awk -v show_file="$show_file" -v all="$all" -v pat="$(printf '%s' "$pattern" | tr '[:upper:]' '[:lower:]')" '
        function flush() {
          if (hit || all) {
            # date が無ければディレクトリ名の先頭 YYYY-MM-DD を使う
            if (date == "") date = substr(dir, 7, 10)
            printf "%s\t%s\t[%s]\n", date, (show_file ? path : dir), cats
          }
          hit = 0; date = ""; cats = ""; infm = 0
        }
        FNR == 1 {
          if (NR > 1) flush()
          path = FILENAME; dir = path; sub(/\/index\.qmd$/, "", dir)
          if ($0 ~ /^---[ \t]*$/) infm = 1
          next
        }
        !infm { next }
        /^---[ \t]*$/ { infm = 0; next }
        /^date:/ {
          date = $0; sub(/^date:[ \t]*/, "", date); gsub(/["\047 \t]/, "", date)
        }
        /^categories:/ {
          c = $0; sub(/^categories:[ \t]*\[/, "", c); sub(/\][ \t]*$/, "", c)
          cats = c
          n = split(c, arr, ",")
          for (i = 1; i <= n; i++) {
            t = arr[i]; gsub(/^[ \t"\047]+|[ \t"\047]+$/, "", t)
            if (tolower(t) ~ pat) hit = 1
          }
        }
        END { flush() }
      ' "${files[@]}" | sort -t$'\t' "${sort_opt[@]}" -k2,2
    )
    if [[ -z "$result" ]]; then
      echo "no posts matched: $pattern" >&2
      exit 1
    fi
    printf '%s\n' "$result" | column -t -s$'\t'
    echo "$(printf '%s\n' "$result" | wc -l) posts matched" >&2
