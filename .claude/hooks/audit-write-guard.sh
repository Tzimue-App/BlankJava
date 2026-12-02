#!/usr/bin/env bash
# PreToolUse guard of the claude-env-auditor subagent (declared in its frontmatter, so it only
# runs while that subagent is active). Needs bash and jq. Fails closed: any doubt blocks (exit 2).
#   Write|Edit : only inside <project root>/.audits/claude-env/
#   Bash       : read-only allowlist, no redirection, no chaining (pipes only between allowed
#                commands), no argument naming a file of the Read deny rules of .claude/settings.json,
#                no path outside the project root (a textual check: symlinks and junctions are not
#                followed)
#   Agent|Task : only the claude-env-analyst subagent (`Agent(name)` restrictions are ignored in
#                subagent frontmatter, so this hook is what enforces it)
# Allowed calls answer with an explicit "allow" so a background run does not stop on a prompt.
# Fail closed: an unexpected error (an exit status other than 0 and 2) becomes a refusal.
trap 'rc=$?; [ "$rc" -eq 0 ] || [ "$rc" -eq 2 ] || { echo "audit guard: unexpected error (exit $rc)." >&2; exit 2; }' EXIT
hook_dir="$(dirname "${BASH_SOURCE[0]}")"
. "$hook_dir/lib.sh"
require_jq 2

input="$(cat)"
block() { echo "audit guard: $1" >&2; exit 2; }

# Fail closed: unparseable input or a missing tool name is refused, never waved through.
tool="$(jq -r '.tool_name // empty' <<<"$input" 2>/dev/null)" || block "hook input is not valid JSON."
[ -n "$tool" ] || block "hook input has no tool_name."
allow() {
  printf '{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"allow","permissionDecisionReason":"audit guard: %s"}}\n' "$1"
  exit 0
}

# long_opt <word> <option>: true when <word> is the long <option> or a prefix of it (git and wc
# accept a unique prefix; jq does not, so its --from-file prefix refusal is a precaution; from `--x`,
# `=value` stripped).
long_opt() { [[ "$1" == --?* && "$2" == "${1%%=*}"* ]]; }

# ignored_listing: for git status and ls-files, refuses `--ignored` and its prefixes. Reads `w`.
ignored_listing() {
  local a
  for a in "${w[@]:2}"; do
    long_opt "$a" --ignored && block "git option '$a' refused (it lists the ignored secret files)."
  done
  return 0
}

# jq_code <filter>: sets `code` to the jq filter with the text of its string literals blanked, so a
# key like ."env" is not read as a builtin. Interpolations (`"\(env)"`) stay code, nested strings
# included; from a comment (`#`) on, everything is kept (fail closed).
jq_code() {
  local s="$1" n=${#1} i c mode=code depth=0 stack=()
  code=""
  for ((i = 0; i < n; i++)); do
    c="${s:i:1}"
    if [ "$mode" = code ]; then
      case "$c" in
        '"') mode=str; code+=" " ;;
        '#') code+="${s:i}"; break ;;
        '(') depth=$((depth + 1)); code+="$c" ;;
        ')')
          if [ "$depth" -eq 0 ] && [ "${#stack[@]}" -gt 0 ]; then
            depth="${stack[${#stack[@]} - 1]}"; unset 'stack[${#stack[@]}-1]'; mode=str; code+=" "
          else
            depth=$((depth - 1)); code+="$c"
          fi
          ;;
        *) code+="$c" ;;
      esac
    else
      code+=" "
      case "$c" in
        '"') mode=code ;;
        '\')
          if [ "${s:i+1:1}" = '(' ]; then stack+=("$depth"); depth=0; mode=code; fi
          i=$((i + 1))
          ;;
      esac
    fi
  done
}

# tokenize <command>: splits a one-line command into the words bash would see after quote removal,
# and into pipe segments. Fills `words` and `seg_start`: the index in `words` of the first word of
# each segment, then the word count (segment s ends before words[seg_start[s+1]]). Single quotes
# are literal; double quotes refuse `$`, backquote and backslash; outside quotes, every character
# that would redirect, chain, substitute, expand or glob is refused.
tokenize() {
  local s="$1" n=${#1} i c q="" word="" inword=0
  words=() seg_start=(0)
  end_word() {
    if [ "$inword" = 1 ]; then words+=("$word"); word=""; inword=0; fi
  }
  # end_seg: the segment must have added words; the next one (or the end marker) starts here.
  end_seg() {
    [ "${#words[@]}" -gt "${seg_start[${#seg_start[@]} - 1]}" ] || block "empty pipe segment."
    seg_start+=("${#words[@]}")
  }
  for ((i = 0; i < n; i++)); do
    c="${s:i:1}"
    if [ "$q" = "'" ]; then
      if [ "$c" = "'" ]; then q=""; else word+="$c"; fi
      continue
    fi
    if [ "$q" = '"' ]; then
      case "$c" in
        '"') q="" ;;
        '$' | '`' | '\') block "\$, backquote and backslash are refused inside double quotes (use single quotes)." ;;
        *) word+="$c" ;;
      esac
      continue
    fi
    case "$c" in
      ' ' | $'\t') end_word ;;
      "'" | '"') q="$c"; inword=1 ;;
      '|')
        [ "${s:i+1:1}" = '|' ] && block "chaining is refused."
        end_word; end_seg
        ;;
      '>' | '<' | ';' | '&' | '`' | '$' | '\' | '(' | ')')
        block "redirection, chaining (; & ||), substitution and unquoted \$ ( ) \\ are refused." ;;
      '*' | '?' | '[' | '{' | '}')
        block "unquoted glob and brace patterns (* ? [ { }) are refused: name the files, or use the Glob tool." ;;
      *) word+="$c"; inword=1 ;;
    esac
  done
  [ -z "$q" ] || block "unterminated quote."
  end_word; end_seg
}

# jq helpers shared by the checks below: backslashes as `/`, `.` and `..` resolved.
# shellcheck disable=SC2016
jq_defs='
def slashes: gsub("\\\\"; "/");
def resolve:
  split("/")
  | reduce .[] as $s ([];
      if $s == "" or $s == "." then .
      elif $s == ".." then (if length > 0 and .[-1] != ".." then .[:-1] else . + [$s] end)
      else . + [$s] end)
  | join("/");
def drive_colon($t; $i): $i >= 1 and ($t[$i - 1:$i] | test("^[A-Za-z]$"))
  and ($i == 1 or ($t[$i - 2:$i - 1] | test("^[=:]$")));
# candidates($drive): the word whole, from after every `:` or `=` (`HEAD:path`, `--opt=path`) and,
# for a short option (`-f.env`), from after every character of it. With $drive, the `:` of a drive
# (`C:/x`, `--a=C:/x`) does not start a path.
def candidates($drive):
  . as $t
  | [$t]
    + [range(0; length) as $i
        | select($t[$i:$i + 1] == "=" or ($t[$i:$i + 1] == ":" and (($drive and drive_colon($t; $i)) | not)))
        | $t[$i + 1:]]
    + (if startswith("-") and (startswith("--") | not) then [range(1; length) as $i | $t[$i:]] else [] end);
'

# jq program reading one word per line (the project root as $root, the settings.json content as $s,
# the hook input as $in). It prints `outside<TAB><word>` for the first word naming a path outside the
# project root; when there is none, `denied<TAB><word>` for the first word naming a path matched by a
# `Read(//...)` deny rule of settings.json; otherwise nothing.
#
# Outside the root: each word, `candidates(true)`, resolved from the hook's cwd (a word starting with
# `~` or drive-relative, like `C:x`, counts as outside). `/c/x` is read as `c:/x`; a Windows root
# compares case folded.
#
# Deny rules: the rule's own folder included (`infra/secrets/**` also matches `infra/secrets`). Each
# word is checked as `candidates(false)`, with backslashes read as `/`, relative to the hook's cwd,
# case folded (as the Read rules on Windows). Each path is also checked as Win32 opens it: trailing
# dots and spaces of a folder or file name dropped (`x.pem.`), and each name cut at its first `:`
# (`x.pem:stream`); then `.` and `..` are resolved. Fails when settings.json has no such rule. Glob
# to regex as in tests/test_claude_settings.py: `*` and `?` stay within a folder, a class keeps a
# leading ^ or ! literal and reads `--` as a range ending at `-`.
# shellcheck disable=SC2016
path_checks='
def winpath: slashes | sub("^/(?<d>[A-Za-z])/"; "\(.d):/");
def seg_re:
  [scan("\\[[^\\]]*\\]|.")]
  | map(if startswith("[") and length > 1 and endswith("]") then
          "[" + (.[1:-1] | gsub("--"; "-\\-") | if startswith("^") or startswith("!") then "\\" + . else . end) + "]"
        elif . == "*" then "[^/]*"
        elif . == "?" then "[^/]"
        elif test("^[A-Za-z0-9_]$") or (explode[0] > 127) then .
        else "\\" + . end)
  | join("");
def glob_re:
  split("/") as $p | ($p | length) as $n
  | reduce range(0; $n) as $i ("";
      . + (if $p[$i] == "**" then
             (if $i == 0 then "(?:^|.*/)" elif $i == $n - 1 then "(?:/.*)?" else "(?:/[^/]*)*/" end)
           else
             (if $i > 0 and $p[$i - 1] != "**" then "/" else "" end) + ($p[$i] | seg_re)
           end))
  | "^" + . + "$";
def names(f): split("/") | map(f) | join("/");
def trimmed: if . == "." or . == ".." then . else sub("[. ]+$"; "") end;
def win32: [., names(trimmed), names(split(":")[0] // ""), names(split(":")[0] // "" | trimmed)][];
[inputs] as $ws
| (($root | winpath | resolve) as $r0
   | ($r0 | test("^[A-Za-z]:")) as $win
   | (if $win then $r0 | ascii_downcase else $r0 end) as $r
   | ($in.cwd // $root | winpath) as $c
   | first($ws[] as $w
       | $w | candidates(true)[] | winpath
       | if startswith("~") or test("^[A-Za-z]:([^/]|$)") then "outside\t" + $w
         else (if test("^(/|[A-Za-z]:/)") then . else $c + "/" + . end) | resolve
           | (if $win then ascii_downcase else . end)
           | select(. != $r and (startswith($r + "/") | not)) | "outside\t" + $w
         end) // "") as $outside
| if $outside != "" then $outside
  else
    ($s[0].permissions.deny // []
      | map(select(type == "string" and startswith("Read(//") and endswith(")")) | .[7:-1] | glob_re)) as $res
    | if ($res | length) == 0 then error("no Read(//...) deny rule in .claude/settings.json") else . end
    | ($in.cwd // "" | slashes) as $c
    | first($ws[] as $w
        | $w | candidates(false)[] | slashes
        | (if test("^(/|~|[A-Za-z]:/)") or $c == "" then . else $c + "/" + . end) | win32 | resolve
        | . as $p | select(any($res[]; . as $r | $p | test($r; "i")))
        | "denied\t" + $w) // empty
  end
'

case "$tool" in
  Write | Edit)
    file="$(jq -r '.tool_input.file_path // empty' <<<"$input")"
    [ -n "$file" ] || block "no target path."
    rel="$(relative_target "$file")"
    # Own folder in its exact case: in a case-sensitive root, .Audits/ is another folder, not git-ignored.
    case "$rel" in
      *..*) block "'..' in the path is refused: $rel" ;;
      .audits/claude-env/?*) allow "write inside .audits/claude-env/" ;;
      *) block "writes are limited to .audits/claude-env/ (target: $rel)." ;;
    esac
    ;;

  Agent | Task)
    sub="$(jq -r '.tool_input.subagent_type // empty' <<<"$input")"
    [ "$sub" = "claude-env-analyst" ] || block "only the claude-env-analyst subagent may be spawned (asked: '${sub:-none}')."
    allow "spawn of claude-env-analyst"
    ;;

  Bash)
    cmd="$(jq -r '.tool_input.command // empty' <<<"$input")"
    [ -n "$cmd" ] || block "empty command."
    case "$cmd" in *$'\n'*) block "multi-line commands are refused." ;; esac
    # The tokenizer is quadratic in the command length: cap it well inside the hook timeout.
    [ "${#cmd}" -le 4096 ] || block "commands over 4096 characters are refused."
    tokenize "$cmd"
    # The path check reads a short-option word from after each of its characters (`-f.env`), which
    # is quadratic in its length: cap the total, or a timed-out hook would let the call through.
    short=0
    for a in "${words[@]}"; do
      [[ "$a" == -* && "$a" != --* ]] && short=$((short + ${#a}))
    done
    [ "$short" -le 64 ] || block "short options over 64 characters in all are refused."
    exempt=()
    # Every pipe segment must be an allowed read-only command.
    for ((s = 0; s + 1 < ${#seg_start[@]}; s++)); do
      w=("${words[@]:seg_start[s]:seg_start[s + 1] - seg_start[s]}")
      for a in "${w[@]}"; do
        # NTFS streams (`x.pem::$DATA`) open a file under another name.
        case "$a" in *::*) block "'::' is refused (NTFS stream)." ;; esac
        # Windows 8.3 short names (ENV~1, SECRET~1) open a file under another name. Not for git:
        # it reads no untracked file content, and revisions need `HEAD~1`.
        [ "${w[0]}" != git ] && [[ "$a" =~ ~[0-9] ]] && block "'$a': '~<digit>' (Windows short name) is refused."
      done
      case "${w[0]}" in
        head | tail | pwd | date) ;;
        wc)
          # --files0-from (or a prefix of it, from `--f`) reads file names the path check never sees.
          for a in "${w[@]:1}"; do
            long_opt "$a" --files0-from && block "wc option '$a' refused (it reads a list of file names)."
          done
          ;;
        ls)
          for a in "${w[@]:1}"; do
            [[ "$a" =~ ^-[^-]*R ]] && block "ls -R is refused (it lists the secret folders)."
            [[ "$a" == --?* && "recursive" == "${a#--}"* ]] && block "ls --recursive is refused (it lists the secret folders)."
          done
          ;;
        jq)
          filter_k=0
          for a in "${w[@]:1}"; do
            case "$a" in -L* | --library-path*) block "jq option '$a' refused." ;; esac
          done
          # The filter is the first argument that is neither an option nor an option's value. It is
          # left out of the path check (`jq .env f.json`) only when every option before it is known.
          k=1
          while [ "$k" -lt "${#w[@]}" ]; do
            a="${w[k]}"
            case "$a" in
              --arg | --argjson | --slurpfile | --rawfile) k=$((k + 3)); continue ;;
              --indent) k=$((k + 2)); continue ;;
              --null-input | --raw-input | --slurp | --compact-output | --raw-output | --raw-output0 | \
                --join-output | --ascii-output | --sort-keys | --color-output | --monochrome-output | \
                --unbuffered | --exit-status | --seq | --stream | --stream-errors | --tab | --binary | \
                --args | --jsonargs) ;;
              # A word with no letter or `-` after its `-` is no option: jq reads it as the filter.
              -[!A-Za-z-]*) exempt+=($((seg_start[s] + k))); filter_k=$k; break ;;
              -*) [[ "$a" =~ ^-[nrjascCMSeRhV]+$ ]] || break ;;
              *) exempt+=($((seg_start[s] + k))); filter_k=$k; break ;;
            esac
            k=$((k + 1))
          done
          # -f (glued short options included) and --from-file read the program from a file. jq parses
          # options anywhere, so every word but the filter is checked (`-.foo` is a filter, not -f);
          # when the filter is unknown, every word is.
          for ((k = 1; k < ${#w[@]}; k++)); do
            [ "$k" -eq "$filter_k" ] && continue
            a="${w[k]}"
            [[ "$a" =~ ^-[^-]*f ]] || long_opt "$a" --from-file \
              && block "jq option '$a' refused (-f and --from-file read the program from a file)."
          done
          # jq modules (import, include) load files that the path check cannot see; env and $ENV
          # print the process environment (outside string literals: ."env" and .env are keys; jq 1.6
          # also reads `$ ENV`, with blanks after the `$`). Only the filter is checked when it is
          # known; otherwise every argument is.
          if [ "$filter_k" -gt 0 ]; then kw=("${w[filter_k]}"); else kw=("${w[@]:1}"); fi
          env_re='((^|[^A-Za-z0-9_$.]|\.\.)env|[$][[:space:]]*ENV)([^A-Za-z0-9_]|$)'
          for a in "${kw[@]}"; do
            [[ "$a" =~ (^|[^A-Za-z0-9_$])(import|include)([^A-Za-z0-9_]|$) ]] && block "jq import and include are refused."
            jq_code "$a"
            [[ "$code" =~ $env_re ]] \
              && block "jq env and \$ENV are refused (they print the environment variables)."
          done
          ;;
        claude)
          [ "${w[1]:-}" = "--version" ] && [ "${#w[@]}" -eq 2 ] || block "only 'claude --version' is allowed."
          ;;
        git)
          case "${w[1]:-}" in
            log | rev-parse | check-ignore | show) ;;
            status) ignored_listing ;;
            diff)
              # Implicit --no-index (diff any two files): git checks it when exactly two arguments
              # remain after the leading options (and a `--`), and one is outside the repository.
              k=2 after_dd=0
              while [ "$k" -lt "${#w[@]}" ] && [[ "${w[k]}" == -* ]]; do
                if [ "${w[k]}" = -- ]; then after_dd=1; k=$((k + 1)); break; fi
                k=$((k + 1))
              done
              if [ $((${#w[@]} - k)) -eq 2 ] \
                && { [ "$after_dd" = 1 ] || [[ "${w[k]}" != -* && "${w[k + 1]}" != -* ]]; }; then
                block "git diff with exactly two revisions or paths is refused (implicit --no-index): write 'git diff a..b' or 'git diff a b --'."
              fi
              # Second layer: no path word may have a `..` segment (the path check below also keeps
              # every word inside the project).
              after_dd=0
              for a in "${w[@]:2}"; do
                if [ "$after_dd" = 0 ] && [ "$a" = -- ]; then after_dd=1; continue; fi
                [ "$after_dd" = 1 ] || [[ "$a" != -* ]] || continue
                [[ "/${a//\\//}/" == */../* ]] && block "git diff: '$a' has a '..' segment."
              done
              ;;
            ls-files)
              ignored_listing
              exclude_standard=0 others=0
              for a in "${w[@]:2}"; do
                [[ "$a" =~ ^-[^-]*i ]] && block "git ls-files -i is refused (it lists the ignored secret files)."
                # Exclude patterns ('!secrets') can re-include ignored files: only --exclude-standard.
                # Short options glued (`-x!p`, `-ox`), `=value` and prefixes of the long ones (git
                # accepts a unique prefix) are all refused.
                [[ "$a" =~ ^-[^-]*[xX] ]] || long_opt "$a" --exclude || long_opt "$a" --exclude-from \
                  || long_opt "$a" --exclude-per-directory \
                  && block "git ls-files option '$a' refused (exclude patterns can list ignored files)."
                [ "$a" = --exclude-standard ] && exclude_standard=1
                { [[ "$a" =~ ^-[^-]*o ]] || long_opt "$a" --others; } && others=1
              done
              [ "$others" = 0 ] || [ "$exclude_standard" = 1 ] \
                || block "git ls-files -o is refused without --exclude-standard (it lists the ignored secret files)."
              ;;
            branch)
              for a in "${w[@]:2}"; do
                case "$a" in
                  --show-current | --list | -a | -r | -v | -vv) ;;
                  *) block "git branch: argument '$a' refused (read-only listing only)." ;;
                esac
              done
              ;;
            *) block "git subcommand '${w[1]:-}' is not in the read-only list." ;;
          esac
          for a in "${w[@]}"; do
            case "$a" in
              --output* | --ext-diff | --textconv | --no-index) block "git option '$a' refused." ;;
              # Pathspec globs and magic reach names the literal path check does not see.
              *'*'* | *'?'* | *'['* | :/* | ':!'* | ':^'* | ':('*)
                block "git: '$a' refused (pathspec glob or magic)." ;;
            esac
          done
          ;;
        *) block "command '${w[0]}' is not in the read-only list (ls, wc, head, tail, pwd, date, jq, claude --version, git status|log|diff|show|ls-files|rev-parse|check-ignore|branch listing)." ;;
      esac
    done
    # No word may name a path outside the project root (`~/…`, another drive, an absolute path, `..`),
    # nor a secret file (the Read deny rules do not cover Bash).
    checked=()
    for ((k = 0; k < ${#words[@]}; k++)); do
      [[ " ${exempt[*]} " == *" $k "* ]] || checked+=("${words[k]}")
    done
    # The path check also reads each word from after each of its `=` and `:` (`--opt=path`,
    # `HEAD:path`), which is quadratic in their number: cap the total, as for the short options.
    seps=0
    for a in "${checked[@]}"; do
      t="${a//[^=:]/}"; seps=$((seps + ${#t}))
    done
    [ "$seps" -le 64 ] || block "more than 64 '=' and ':' in all the checked arguments are refused (a jq filter is not counted)."
    # One word per line on stdin (a word has no newline: multi-line commands are refused above).
    root="$(project_root)"
    found="$(printf '%s\n' "${checked[@]}" \
      | jq -nRr --arg root "$root" --slurpfile s "$hook_dir/../settings.json" --argjson in "$input" \
        "$jq_defs$path_checks" 2>/dev/null)" \
      || block "cannot check the paths against the project root and the Read deny rules of .claude/settings.json."
    case "$found" in
      "") ;;
      outside$'\t'*) block "'${found#outside$'\t'}' names a path outside the project: every path must stay inside the repository." ;;
      denied$'\t'*) block "'${found#denied$'\t'}' names a file protected by the Read deny rules of .claude/settings.json." ;;
      *) block "unexpected output of the path check." ;;
    esac
    allow "read-only command"
    ;;

  *) exit 0 ;;
esac
