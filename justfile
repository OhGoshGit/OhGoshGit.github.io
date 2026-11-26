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
