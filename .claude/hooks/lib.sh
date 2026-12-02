#!/usr/bin/env bash
# Shared helpers for the Claude Code hooks. Needs bash and jq (Git for Windows + jq on Windows).

# require_jq <exit code when jq is missing>: a guard fails closed (2), a convenience fails open (1).
require_jq() {
  command -v jq >/dev/null 2>&1 || { echo "hook: jq is required (https://jqlang.org)" >&2; exit "${1:-1}"; }
}

# Project root, with forward slashes (CLAUDE_PROJECT_DIR is a Windows path under Git Bash).
project_root() {
  local root="${CLAUDE_PROJECT_DIR:-$(pwd)}"
  root="$(printf '%s' "$root" | tr '\\' '/')"
  printf '%s' "${root%/}"
}

# Key a hook matches its `case` patterns on: on Windows (cygpath available) the file system ignores
# case, so the key is lower-cased and callers match lower-case patterns; elsewhere it is the path as is.
path_key() {
  if command -v cygpath >/dev/null 2>&1; then
    printf '%s' "${1,,}"
  else
    printf '%s' "$1"
  fi
}

# Path of the file the tool targets, relative to the project root when inside it, in its original case.
# Windows paths are converted, then ".." segments are resolved (cygpath, else realpath -m, else
# a path containing ".." is kept as is and left to the caller).
# The root prefix is compared on path_key, so it ignores case on Windows only; callers match the
# result with path_key to ignore case too (or as is, to match the exact case), and use it as is to
# reach the file (a case-sensitive folder stays exact).
relative_target() {
  local file="$1" root
  root="$(project_root)"
  file="$(printf '%s' "$file" | tr '\\' '/')"
  if command -v cygpath >/dev/null 2>&1; then
    file="$(cygpath -m "$file" 2>/dev/null || printf '%s' "$file")"
    root="$(cygpath -m "$root" 2>/dev/null || printf '%s' "$root")"
  elif command -v realpath >/dev/null 2>&1; then
    file="$(realpath -m -- "$file" 2>/dev/null || printf '%s' "$file")"
    root="$(realpath -m -- "$root" 2>/dev/null || printf '%s' "$root")"
  fi
  case "$(path_key "$file")" in
    "$(path_key "$root")"/*) file="${file:${#root}+1}" ;;
  esac
  printf '%s' "$file"
}
